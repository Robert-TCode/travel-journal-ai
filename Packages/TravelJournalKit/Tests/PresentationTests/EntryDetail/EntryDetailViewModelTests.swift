import Domain
import Foundation
import Testing
@testable import Presentation

@MainActor
@Suite("EntryDetailViewModel voice notes and tags")
struct EntryDetailViewModelTests {
    private let entries = MockEntryRepository()
    private let queue = MockIndexingQueue()
    private let media = MockMediaStore()
    private let photo = Entry(tripID: UUID(), text: "", photoNames: ["garden.jpg"], tags: ["garden"], indexingStatus: .done)

    private func makeSUT(
        showing entry: Entry,
        entries: MockEntryRepository? = nil,
        recorder: MockVoiceRecorder = MockVoiceRecorder()
    ) async -> (EntryDetailViewModel, Task<Void, Never>) {
        let entries = entries ?? self.entries
        let trips = FakeTripRepository()
        let sut = EntryDetailViewModel(route: EntryRoute(entryID: entry.id, tripID: entry.tripID), dependencies: AppDependencies(
            availability: MockAvailabilityService(),
            entries: entries,
            trips: trips,
            tripLifecycle: TripLifecycle(repository: trips),
            indexingQueue: queue,
            context: StubContextProvider(),
            media: media,
            recorder: recorder,
            liveIndexing: LiveIndexing(),
            searcher: StubMemorySearcher(),
            stories: .stub()
        ))
        let task = Task { await sut.observeEntry() }
        entries.send([entry])
        while sut.entry == nil { await Task.yield() }
        return (sut, task)
    }

    /// Re-indexed, not enqueued: enqueueing would stamp the memory with today's place and weather.
    @Test(.timeLimit(.minutes(1)))
    func aVoiceNoteIsSavedOnTheMemoryAndIndexedAgain() async {
        let (sut, observing) = await makeSUT(showing: photo)
        defer { observing.cancel() }
        #expect(sut.canAddVoiceNote)

        await sut.voice.start()
        await sut.attachVoiceNote()

        let saved = entries.savedEntries.first
        #expect(saved?.id == photo.id)
        #expect(saved?.audioName == "voice.m4a")
        #expect(saved?.photoNames == ["garden.jpg"])
        #expect(saved?.indexingStatus == .pending)
        #expect(queue.reindexedEntries.map(\.id) == [photo.id])
        #expect(queue.enqueuedEntries.isEmpty)
        #expect(!sut.attachFailed)
    }

    @Test(.timeLimit(.minutes(1)))
    func aMemoryWithARecordingOffersNoSecond() async {
        let (sut, observing) = await makeSUT(showing: photo.attachingVoiceNote(named: "first.m4a"))
        defer { observing.cancel() }

        #expect(!sut.canAddVoiceNote)
    }

    @Test(.timeLimit(.minutes(1)))
    func aVideoOffersNoVoiceNote() async {
        let (sut, observing) = await makeSUT(showing: Entry(tripID: UUID(), text: "", videoName: "clip.mov", indexingStatus: .done))
        defer { observing.cancel() }

        #expect(!sut.canAddVoiceNote)
    }

    @Test(.timeLimit(.minutes(1)))
    func aFailedSaveDeletesTheStoredCopyAndSaysSo() async {
        let failing = MockEntryRepository(failing: true)
        let (sut, observing) = await makeSUT(showing: photo, entries: failing)
        defer { observing.cancel() }

        await sut.voice.start()
        await sut.attachVoiceNote()

        #expect(sut.attachFailed)
        #expect(media.deletedPhotos == ["voice.m4a"])
        #expect(queue.reindexedEntries.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func aRecordingTooShortChangesNothing() async {
        let (sut, observing) = await makeSUT(showing: photo, recorder: MockVoiceRecorder(recording: nil))
        defer { observing.cancel() }

        await sut.voice.start()
        await sut.attachVoiceNote()

        #expect(entries.savedEntries.isEmpty)
        #expect(sut.voice.tooShort)
    }

    @Test(.timeLimit(.minutes(1)))
    func anAddedTagIsSavedCleanedAndShownAtOnce() async {
        let (sut, observing) = await makeSUT(showing: photo)
        defer { observing.cancel() }

        await sut.addTag(" Koi Pond ")

        #expect(entries.savedEntries.map(\.tags) == [["garden", "koi pond"]])
        #expect(sut.entry?.tags == ["garden", "koi pond"])
    }

    @Test(.timeLimit(.minutes(1)))
    func aRemovedTagKeepsTheMood() async {
        var happyGarden = photo
        happyGarden.tags = ["garden", "maple", "happy"]
        let (sut, observing) = await makeSUT(showing: happyGarden)
        defer { observing.cancel() }

        await sut.removeTag("garden")

        #expect(entries.savedEntries.map(\.tags) == [["maple", "happy"]])
    }

    /// An edit that changes nothing would still re-index the entry in Spotlight.
    @Test(.timeLimit(.minutes(1)))
    func aTagAlreadyThereSavesNothing() async {
        let (sut, observing) = await makeSUT(showing: photo)
        defer { observing.cancel() }

        await sut.addTag("Garden")

        #expect(entries.savedEntries.isEmpty)
    }

    /// Indexing would save its own copy when it finishes and undo the edit.
    @Test(.timeLimit(.minutes(1)))
    func tagsCantBeEditedWhileIndexingRuns() async {
        var pending = photo
        pending.indexingStatus = .pending
        let (sut, observing) = await makeSUT(showing: pending)
        defer { observing.cancel() }

        await sut.addTag("koi")

        #expect(!sut.canEditTags)
        #expect(entries.savedEntries.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func aFailedTagSaveSaysSoAndKeepsTheOldTags() async {
        let failing = MockEntryRepository(failing: true)
        let (sut, observing) = await makeSUT(showing: photo, entries: failing)
        defer { observing.cancel() }

        await sut.removeTag("garden")

        #expect(sut.tagEditFailed)
        #expect(sut.entry?.tags == ["garden"])
    }
}

@MainActor
@Suite("EntryDetailViewModel note")
struct EntryDetailNoteTests {
    private let entries = MockEntryRepository()
    private let queue = MockIndexingQueue()

    private func makeSUT(showing entry: Entry, entries: MockEntryRepository? = nil) async -> (EntryDetailViewModel, Task<Void, Never>) {
        let entries = entries ?? self.entries
        let sut = EntryDetailViewModel(
            route: EntryRoute(entryID: entry.id, tripID: entry.tripID),
            dependencies: .test(entries: entries, indexingQueue: queue)
        )
        let task = Task { await sut.observeEntry() }
        entries.send([entry])
        while sut.entry == nil { await Task.yield() }
        return (sut, task)
    }

    /// The words are stored verbatim (trimmed) and the memory is indexed again, so its tags and search know them.
    @Test(.timeLimit(.minutes(1)))
    func aNoteAddedToAPhotoIsSavedAndIndexedAgain() async {
        let photo = Entry(tripID: UUID(), text: "", photoNames: ["garden.jpg"], tags: ["garden"], indexingStatus: .done)
        let (sut, observing) = await makeSUT(showing: photo)
        defer { observing.cancel() }

        let closes = await sut.saveNote("  Moss everywhere  ")

        #expect(closes)
        #expect(entries.savedEntries.first?.text == "Moss everywhere")
        #expect(entries.savedEntries.first?.indexingStatus == .pending)
        #expect(entries.savedEntries.first?.tags == ["garden"])
        #expect(queue.reindexedEntries.map(\.id) == [photo.id])
    }

    @Test(.timeLimit(.minutes(1)))
    func unchangedWordsSaveNothing() async {
        let note = Entry(tripID: UUID(), text: "Ramen", indexingStatus: .done)
        let (sut, observing) = await makeSUT(showing: note)
        defer { observing.cancel() }

        #expect(await sut.saveNote("Ramen "))
        #expect(entries.savedEntries.isEmpty)
        #expect(queue.reindexedEntries.isEmpty)
    }

    /// A memory that is only words can't be emptied: that would leave nothing to remember.
    @Test(.timeLimit(.minutes(1)))
    func aNoteOnlyMemoryCannotBeEmptied() async {
        let note = Entry(tripID: UUID(), text: "Ramen", indexingStatus: .done)
        let (sut, observing) = await makeSUT(showing: note)
        defer { observing.cancel() }

        #expect(!sut.noteCanBeEmpty)
        #expect(await sut.saveNote("   ") == false)
        #expect(entries.savedEntries.isEmpty)
    }

    /// With a photo left, the words can go: the editor allows an empty Save.
    @Test(.timeLimit(.minutes(1)))
    func aPhotoMemorysNoteCanBeEmptied() async {
        let photo = Entry(tripID: UUID(), text: "Moss", photoNames: ["garden.jpg"], indexingStatus: .done)
        let (sut, observing) = await makeSUT(showing: photo)
        defer { observing.cancel() }

        #expect(sut.noteCanBeEmpty)
        #expect(await sut.saveNote(""))
        #expect(entries.savedEntries.first?.text == "")
    }

    /// Indexing saves its own copy when it finishes, which would undo the edit.
    @Test(.timeLimit(.minutes(1)))
    func theNoteCantBeEditedWhileIndexingRuns() async {
        let pending = Entry(tripID: UUID(), text: "Ramen", indexingStatus: .pending)
        let (sut, observing) = await makeSUT(showing: pending)
        defer { observing.cancel() }

        #expect(!sut.canEditNote)
        #expect(await sut.saveNote("Udon") == false)
        #expect(entries.savedEntries.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func aFailedSaveKeepsTheEditorOpenAndSaysSo() async {
        let failing = MockEntryRepository(failing: true)
        let note = Entry(tripID: UUID(), text: "Ramen", indexingStatus: .done)
        let (sut, observing) = await makeSUT(showing: note, entries: failing)
        defer { observing.cancel() }

        #expect(await sut.saveNote("Udon") == false)
        #expect(sut.noteEditFailed)
        #expect(queue.reindexedEntries.isEmpty)
    }
}

@MainActor
@Suite("EntryDetailViewModel delete")
struct EntryDetailDeleteTests {
    private let media = MockMediaStore()
    private let memory = Entry(tripID: UUID(), text: "", photoNames: ["a.jpg", "b.jpg"], audioName: "voice.m4a", indexingStatus: .done)

    private func makeSUT(entries: MockEntryRepository) async -> (EntryDetailViewModel, Task<Void, Never>) {
        let trips = FakeTripRepository()
        let sut = EntryDetailViewModel(route: EntryRoute(entryID: memory.id, tripID: memory.tripID), dependencies: AppDependencies(
            availability: MockAvailabilityService(),
            entries: entries,
            trips: trips,
            tripLifecycle: TripLifecycle(repository: trips),
            indexingQueue: MockIndexingQueue(),
            context: StubContextProvider(),
            media: media,
            recorder: MockVoiceRecorder(),
            liveIndexing: LiveIndexing(),
            searcher: StubMemorySearcher(),
            stories: .stub()
        ))
        let task = Task { await sut.observeEntry() }
        entries.send([memory])
        while sut.entry == nil { await Task.yield() }
        return (sut, task)
    }

    @Test(.timeLimit(.minutes(1)))
    func deletingRemovesTheRecordThenEveryFile() async {
        let entries = MockEntryRepository()
        let (sut, observing) = await makeSUT(entries: entries)
        defer { observing.cancel() }

        await sut.delete()

        #expect(entries.deletedIDs == [memory.id])
        #expect(media.deletedPhotos == ["a.jpg", "b.jpg", "voice.m4a"])
        #expect(sut.didDelete)
        #expect(!sut.deleteFailed)
    }

    /// The record goes first: if that fails, the memory must still have its files.
    @Test(.timeLimit(.minutes(1)))
    func aFailedDeleteKeepsTheFilesAndSaysSo() async {
        let (sut, observing) = await makeSUT(entries: MockEntryRepository(failing: true))
        defer { observing.cancel() }

        await sut.delete()

        #expect(media.deletedPhotos.isEmpty)
        #expect(!sut.didDelete)
        #expect(sut.deleteFailed)
    }
}
