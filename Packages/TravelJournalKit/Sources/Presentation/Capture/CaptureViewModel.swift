import Domain
import Foundation
import Observation
import UIKit

struct PendingPhoto: Identifiable {
    let id = UUID()
    let data: Data
    let thumbnail: UIImage?
}

/// A recorded video, still in a temporary file until the entry is saved.
struct PendingVideo: Identifiable {
    let id = UUID()
    let url: URL
    let thumbnail: UIImage?
}

/// The capture dock. With an empty draft, a photo, video or voice note is saved the moment it's taken;
/// once words are typed, captures join the draft and Save stores them together.
@MainActor @Observable
final class CaptureViewModel {
    private let dependencies: AppDependencies
    let tripID: UUID

    var noteText = ""
    private(set) var pendingPhotos: [PendingPhoto] = []
    /// At most one per entry, like a voice note's audio.
    private(set) var pendingVideo: PendingVideo?
    private(set) var pendingVoiceNote: URL?
    let voice: VoiceRecording
    /// Starting waits for the microphone; a quick release must wait for it before stopping.
    private var voiceStart: Task<Void, Never>?
    private(set) var isSaving = false
    private(set) var saveFailed = false

    init(tripID: UUID, dependencies: AppDependencies) {
        self.tripID = tripID
        self.dependencies = dependencies
        voice = VoiceRecording(recorder: dependencies.recorder)
    }

    var hasText: Bool {
        !noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasAttachments: Bool {
        !pendingPhotos.isEmpty || pendingVideo != nil || pendingVoiceNote != nil
    }

    /// Something typed or attached that a new capture would join instead of being saved on its own.
    var hasDraft: Bool { hasText || hasAttachments }

    var canSave: Bool { !isSaving && hasDraft }

    /// Every photo comes from the camera, so it also goes to the photo library, like the Camera app.
    func addPhoto(_ data: Data) async {
        await dependencies.cameraRoll?.savePhoto(data)
        // A failed save keeps the photo in the draft, so Save can retry it.
        if !hasDraft, await store(photos: [data]) { return }
        pendingPhotos.append(await Self.pendingPhoto(data))
    }

    private static func pendingPhoto(_ data: Data) async -> PendingPhoto {
        PendingPhoto(data: data, thumbnail: await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: 144, height: 144)))
    }

    func addVideo(at url: URL) async {
        await dependencies.cameraRoll?.saveVideo(at: url)
        if !hasDraft, await store(video: url) { return }
        // The one already in the draft becomes its own memory rather than being thrown away.
        // If that fails, the draft keeps it; the new clip is still in the photo library.
        if let previous = pendingVideo, await store(video: previous.url) == false {
            try? FileManager.default.removeItem(at: url)
            return
        }
        pendingVideo = PendingVideo(url: url, thumbnail: await VideoFrames.thumbnail(of: url, side: 144))
    }

    func beginVoice() {
        guard voiceStart == nil, !voice.isRecording else { return }
        voiceStart = Task { await voice.start() }
    }

    /// Too short (under a second) keeps nothing. In a draft the recording joins it, replacing an earlier one.
    func finishVoice() async {
        await voiceStart?.value
        voiceStart = nil
        guard voice.isRecording, let recording = await voice.finish() else { return }
        if !hasDraft, await store(voiceNote: recording) { return }
        if let previous = pendingVoiceNote {
            try? FileManager.default.removeItem(at: previous)
        }
        pendingVoiceNote = recording
    }

    func cancelVoice() async {
        await voiceStart?.value
        voiceStart = nil
        await voice.cancel()
    }

    /// ✕ on a draft's capture: it leaves the draft as a memory of its own.
    func splitOff(_ photo: PendingPhoto) async {
        guard pendingPhotos.contains(where: { $0.id == photo.id }), await store(photos: [photo.data]) else { return }
        pendingPhotos.removeAll { $0.id == photo.id }
    }

    func splitOffVideo() async {
        guard let video = pendingVideo, await store(video: video.url) else { return }
        if pendingVideo?.id == video.id { pendingVideo = nil }
    }

    func splitOffVoiceNote() async {
        guard let recording = pendingVoiceNote, await store(voiceNote: recording) else { return }
        if pendingVoiceNote == recording { pendingVoiceNote = nil }
    }

    /// Stores the draft as one memory. A recording still running is finished first: Save is how the user says "that's it".
    func save() async {
        if voice.isRecording || voiceStart != nil {
            await finishVoice()
        }
        guard canSave else { return }
        let text = noteText
        let photos = pendingPhotos
        let video = pendingVideo
        let recording = pendingVoiceNote
        guard await store(text: text, photos: photos.map(\.data), video: video?.url, voiceNote: recording) else { return }
        // Words typed while the save ran stay, for the next memory.
        noteText = noteText.hasPrefix(text) ? String(noteText.dropFirst(text.count).drop(while: \.isWhitespace)) : noteText
        pendingPhotos.removeAll { photo in photos.contains { $0.id == photo.id } }
        if pendingVideo?.id == video?.id { pendingVideo = nil }
        if pendingVoiceNote == recording { pendingVoiceNote = nil }
    }

    /// Ending the trip takes the dock away, so whatever is still in the draft is stored first.
    /// False when it couldn't be: the trip should stay open, with the draft and the save error showing.
    func saveDraftBeforeEnding() async -> Bool {
        if hasDraft || voice.isRecording || voiceStart != nil {
            await save()
        }
        return !hasDraft
    }

    /// On failure nothing is left in the store and the temporary files stay, so the draft can retry.
    @discardableResult
    private func store(text: String = "", photos: [Data] = [], video: URL? = nil, voiceNote: URL? = nil) async -> Bool {
        isSaving = true
        saveFailed = false
        defer { isSaving = false }
        var photoNames: [String] = []
        var videoName: String?
        var audioName: String?
        let entry: Entry
        do {
            for data in photos {
                photoNames.append(try await dependencies.media.storePhoto(data))
            }
            if let video {
                videoName = try await dependencies.media.storeVideo(copyingFrom: video)
            }
            if let voiceNote {
                audioName = try await dependencies.media.storeAudio(copyingFrom: voiceNote)
            }
            entry = Entry(
                tripID: tripID,
                text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                photoNames: photoNames,
                audioName: audioName,
                videoName: videoName
            )
            try await dependencies.entries.save(entry)
        } catch {
            for name in photoNames {
                await dependencies.media.deletePhoto(named: name)
            }
            if let videoName {
                await dependencies.media.deleteVideo(named: videoName)
            }
            if let audioName {
                await dependencies.media.deleteAudio(named: audioName)
            }
            saveFailed = true
            return false
        }
        for url in [video, voiceNote].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: url)
        }
        await dependencies.indexingQueue.enqueue(entry)
        return true
    }
}
