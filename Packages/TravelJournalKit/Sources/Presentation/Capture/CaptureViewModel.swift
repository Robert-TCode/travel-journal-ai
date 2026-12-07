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

@MainActor @Observable
final class CaptureViewModel {
    private let dependencies: AppDependencies

    private(set) var availability: AIModelAvailability?
    private(set) var hasLoadedTrips = false
    private(set) var ongoingTrip: Trip?
    private(set) var recentEntries: [Entry] = []

    var tripNameDraft = ""
    private(set) var isStartingTrip = false
    private(set) var startTripFailed = false

    var noteText = "" {
        didSet {
            if !noteText.isEmpty { didSave = false }
        }
    }
    private(set) var pendingPhotos: [PendingPhoto] = []
    /// At most one per entry, like a voice note's audio.
    private(set) var pendingVideo: PendingVideo?
    /// A recording made while photos or a video wait in the composer: it belongs to them, so it waits too.
    private(set) var pendingVoiceNote: URL?
    let voice: VoiceRecording
    private(set) var isSaving = false
    private(set) var didSave = false
    private(set) var saveFailed = false

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        voice = VoiceRecording(recorder: dependencies.recorder)
    }

    var canStartTrip: Bool {
        !isStartingTrip && !tripNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var canSave: Bool {
        ongoingTrip != nil && !isSaving && (hasText || hasPendingVisuals || pendingVoiceNote != nil)
    }

    var hasPendingVisuals: Bool {
        !pendingPhotos.isEmpty || pendingVideo != nil
    }

    /// A photo is silent, so it gets a voice prompt; a video already records what was said, and indexing transcribes it.
    var offersVoicePrompt: Bool {
        !pendingPhotos.isEmpty && pendingVoiceNote == nil
    }

    /// What the inline voice prompt calls the photos it describes.
    var pendingSubject: String {
        pendingPhotos.count > 1 ? "photos" : "photo"
    }

    private var hasText: Bool {
        !noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The stored entry, or while it is being indexed, the same entry with the tags generated so far.
    func displayed(_ entry: Entry) -> Entry {
        dependencies.liveIndexing.preview(of: entry) ?? entry
    }

    func photoURL(for entry: Entry) -> URL? {
        entry.photoNames.first.map(dependencies.media.photoURL(named:))
    }

    func videoURL(for entry: Entry) -> URL? {
        entry.videoName.map(dependencies.media.videoURL(named:))
    }

    /// Every photo comes from the camera, so it also goes to the photo library, even if the memory is never saved.
    func addPhoto(_ data: Data) async {
        await dependencies.cameraRoll?.savePhoto(data)
        let thumbnail = await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: 240, height: 240))
        pendingPhotos.append(PendingPhoto(data: data, thumbnail: thumbnail))
        didSave = false
    }

    func removePhoto(_ photo: PendingPhoto) {
        pendingPhotos.removeAll { $0.id == photo.id }
    }

    /// A second video replaces the first: an entry holds one. Like a photo, it also goes to the photo library.
    func addVideo(at url: URL) async {
        await dependencies.cameraRoll?.saveVideo(at: url)
        if let previous = pendingVideo {
            try? FileManager.default.removeItem(at: previous.url)
        }
        pendingVideo = PendingVideo(url: url, thumbnail: await VideoFrames.thumbnail(of: url, side: 240))
        didSave = false
    }

    func removeVideo() {
        if let pendingVideo {
            try? FileManager.default.removeItem(at: pendingVideo.url)
        }
        pendingVideo = nil
    }

    /// 1 on the day the trip started.
    func dayNumber(of trip: Trip, today: Date = .now, calendar: Calendar = .current) -> Int {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: trip.startedAt), to: calendar.startOfDay(for: today)).day ?? 0
        return days + 1
    }

    /// Runs until the calling task is cancelled (SwiftUI cancels `.task` when the view disappears).
    func observeAvailability() async {
        for await availability in dependencies.availability.availabilityUpdates() {
            self.availability = availability
        }
    }

    func observeTrips() async {
        for await trips in await dependencies.trips.tripUpdates() {
            ongoingTrip = trips.first(where: \.isOngoing)
            hasLoadedTrips = true
        }
    }

    /// Restarted by the view whenever the ongoing trip changes.
    func observeRecentEntries() async {
        guard let tripID = ongoingTrip?.id else {
            recentEntries = []
            return
        }
        for await entries in await dependencies.entries.entryUpdates(tripID: tripID) {
            recentEntries = entries
        }
    }

    /// Suggests the current city as the trip name; never overwrites what the user typed.
    func suggestTripName() async {
        guard tripNameDraft.isEmpty, let placeName = await dependencies.context.currentContext().placeName else { return }
        if tripNameDraft.isEmpty {
            tripNameDraft = placeName.components(separatedBy: ",").first ?? placeName
        }
    }

    func startTrip() async {
        guard canStartTrip else { return }
        isStartingTrip = true
        startTripFailed = false
        defer { isStartingTrip = false }
        do {
            _ = try await dependencies.tripLifecycle.start(named: tripNameDraft)
            tripNameDraft = ""
        } catch {
            startTripFailed = true
        }
    }

    func endOngoingTrip() async {
        guard let ongoingTrip else { return }
        try? await dependencies.tripLifecycle.end(ongoingTrip)
    }

    /// With photos or a video in the composer, the recording joins them and is saved with them.
    /// On its own, a voice note is its own entry: the audio is saved right away, the transcript follows with indexing.
    func finishRecording() async {
        guard let recording = await voice.finish() else { return }
        if hasPendingVisuals {
            removeVoiceNote()
            pendingVoiceNote = recording
            didSave = false
            return
        }
        guard let tripID = ongoingTrip?.id else { return }
        saveFailed = false
        do {
            let audioName = try await dependencies.media.storeAudio(copyingFrom: recording)
            let entry = Entry(tripID: tripID, text: "", audioName: audioName)
            do {
                try await dependencies.entries.save(entry)
            } catch {
                await dependencies.media.deleteAudio(named: audioName)
                throw error
            }
            try? FileManager.default.removeItem(at: recording)
            didSave = true
            await dependencies.indexingQueue.enqueue(entry)
        } catch {
            saveFailed = true
        }
    }

    func removeVoiceNote() {
        if let pendingVoiceNote {
            try? FileManager.default.removeItem(at: pendingVoiceNote)
        }
        pendingVoiceNote = nil
    }

    /// The screen never waits for indexing, and may disappear while it runs.
    /// Saving mid-recording keeps the recording: tapping Save is the natural way to say "that's it".
    func save() async {
        if voice.isRecording && hasPendingVisuals {
            await finishRecording()
        }
        guard canSave, let tripID = ongoingTrip?.id else { return }
        isSaving = true
        didSave = false
        saveFailed = false
        defer { isSaving = false }

        let entry: Entry
        var photoNames: [String] = []
        var videoName: String?
        var audioName: String?
        do {
            for photo in pendingPhotos {
                photoNames.append(try await dependencies.media.storePhoto(photo.data))
            }
            if let pendingVideo {
                videoName = try await dependencies.media.storeVideo(copyingFrom: pendingVideo.url)
            }
            if let pendingVoiceNote {
                audioName = try await dependencies.media.storeAudio(copyingFrom: pendingVoiceNote)
            }
            entry = Entry(tripID: tripID, text: noteText, photoNames: photoNames, audioName: audioName, videoName: videoName)
            try await dependencies.entries.save(entry)
        } catch {
            // The user keeps the media in the composer and may retry; copies from this attempt would be orphans.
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
            return
        }
        noteText = ""
        pendingPhotos = []
        removeVideo()
        removeVoiceNote()
        didSave = true
        await dependencies.indexingQueue.enqueue(entry)
    }
}
