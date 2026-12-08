import DesignSystem
import Domain
import Foundation
import Observation

@MainActor @Observable
final class EntryDetailViewModel {
    let route: EntryRoute
    private let dependencies: AppDependencies

    /// Follows the stored entry, so tags that finish indexing while the screen is open appear.
    private(set) var entry: Entry?
    let voice: VoiceRecording
    private(set) var attachFailed = false

    /// Read once: the switch is flipped on the Trips screen, before a memory opens.
    let canAsk: Bool
    var question = ""
    private(set) var isAsking = false
    /// The latest answer, until the user saves it or asks again.
    private(set) var answer: SavedAnswer?
    private(set) var askFailure: MemoryAnswerError?
    private(set) var saveAnswerFailed = false
    private(set) var tagEditFailed = false
    /// Settable so the alert that reports it can be dismissed.
    var deleteFailed = false
    /// Set once the memory is gone, so the screen can close itself.
    private(set) var didDelete = false

    init(route: EntryRoute, dependencies: AppDependencies) {
        self.route = route
        self.dependencies = dependencies
        voice = VoiceRecording(recorder: dependencies.recorder)
        canAsk = dependencies.answerer != nil && dependencies.cloudSwitch.usesCloud
    }

    func ask() async {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canAsk, !isAsking, !question.isEmpty, let entry, let answerer = dependencies.answerer else { return }
        isAsking = true
        askFailure = nil
        answer = nil
        defer { isAsking = false }
        let tripName = try? await dependencies.trips.trip(withID: route.tripID)?.name
        do {
            answer = SavedAnswer(question: question, text: try await answerer.answer(question, about: entry, inTrip: tripName))
        } catch let failure as MemoryAnswerError {
            askFailure = failure
        } catch {
            askFailure = .unexpected
        }
    }

    /// Indexing saves its own copy of the entry when it finishes, which would drop an answer saved meanwhile.
    var canSaveAnswer: Bool {
        answer != nil && entry?.indexingStatus != .pending
    }

    func saveAnswer() async {
        guard canSaveAnswer, let answer, var entry else { return }
        saveAnswerFailed = false
        entry.savedAnswers.append(answer)
        do {
            try await dependencies.entries.save(entry)
            self.answer = nil
            question = ""
        } catch {
            saveAnswerFailed = true
        }
    }

    /// One recording per memory, as in Capture.
    /// Not for a video: it already holds what was said, and indexing transcribes it.
    var canAddVoiceNote: Bool {
        entry.map { $0.audioName == nil && $0.videoName == nil } ?? false
    }

    /// Saved straight onto the memory, then indexed again so its tags and search hear what was said.
    func attachVoiceNote() async {
        guard let recording = await voice.finish(), let entry, entry.audioName == nil else { return }
        attachFailed = false
        do {
            let audioName = try await dependencies.media.storeAudio(copyingFrom: recording)
            let updated = entry.attachingVoiceNote(named: audioName)
            do {
                try await dependencies.entries.save(updated)
            } catch {
                await dependencies.media.deleteAudio(named: audioName)
                throw error
            }
            try? FileManager.default.removeItem(at: recording)
            await dependencies.indexingQueue.reindex(updated)
        } catch {
            try? FileManager.default.removeItem(at: recording)
            attachFailed = true
        }
    }

    func audioURL(of entry: Entry) -> URL? {
        entry.audioName.map(dependencies.media.audioURL(named:))
    }

    func observeEntry() async {
        for await entries in await dependencies.entries.entryUpdates(tripID: route.tripID) {
            entry = entries.first { $0.id == route.entryID }
        }
    }

    func photoURLs(of entry: Entry) -> [URL] {
        entry.photoNames.map(dependencies.media.photoURL(named:))
    }

    func videoURL(of entry: Entry) -> URL? {
        entry.videoName.map(dependencies.media.videoURL(named:))
    }

    /// Mood is stored as one of the tags; it's shown apart so it doesn't read like a topic.
    func mood(of entry: Entry) -> String? {
        entry.tags.first { Mood(rawValue: $0) != nil }
    }

    func topics(of entry: Entry) -> [String] {
        entry.tags.filter { Mood(rawValue: $0) == nil }
    }

    /// Not while indexing runs: it saves its own copy of the entry at the end, which would undo the edit.
    var canEditTags: Bool {
        entry.map { $0.indexingStatus != .pending } ?? false
    }

    func addTag(_ tag: String) async {
        guard let entry else { return }
        await saveTopics(topics(of: entry) + [tag])
    }

    func removeTag(_ tag: String) async {
        guard let entry else { return }
        await saveTopics(topics(of: entry).filter { $0 != tag })
    }

    private func saveTopics(_ topics: [String]) async {
        guard canEditTags, let entry else { return }
        let updated = entry.replacingTopics(topics)
        guard updated.tags != entry.tags else { return }
        tagEditFailed = false
        do {
            try await dependencies.entries.save(updated)
            self.entry = updated
        } catch {
            tagEditFailed = true
        }
    }

    /// Not while indexing runs, for the same reason as tags.
    var canEditNote: Bool {
        entry.map { $0.indexingStatus != .pending } ?? false
    }

    private(set) var noteEditFailed = false

    /// Words can be cleared only when a photo, video or voice note is left to remember.
    var noteCanBeEmpty: Bool {
        entry.map { $0.hasVisuals || $0.audioName != nil } ?? false
    }

    /// Returns whether the editor can close.
    func saveNote(_ text: String) async -> Bool {
        guard canEditNote, let entry else { return false }
        let updated = entry.replacingNote(with: text)
        guard updated.text != entry.text else { return true }
        guard !updated.text.isEmpty || noteCanBeEmpty else { return false }
        noteEditFailed = false
        do {
            try await dependencies.entries.save(updated)
            self.entry = updated
            await dependencies.indexingQueue.reindex(updated)
            return true
        } catch {
            noteEditFailed = true
            return false
        }
    }

    func delete() async {
        guard let entry, !didDelete else { return }
        deleteFailed = false
        do {
            try await EntryDeletion(entries: dependencies.entries, media: dependencies.media).delete(entry)
            didDelete = true
        } catch {
            deleteFailed = true
        }
    }

    /// "Owakudani · Hakone, Kanagawa".
    func place(of entry: Entry) -> String? {
        let parts = [entry.landmark, entry.placeName].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
