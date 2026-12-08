import Foundation
import Synchronization
import Testing
import Domain

@Suite("IndexingCoordinator")
struct IndexingCoordinatorTests {
    @Test(.timeLimit(.minutes(1)))
    func storesTheIndexedEntry() async {
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(),
            indexer: MockEntryIndexer(returning: .success(EntryIndex(tags: ["walking"], mood: .tired))),
            repository: repository,
            live: LiveIndexing()
        )
        let entry = Entry(tripID: UUID(), text: "Walked 20k steps.")

        await sut.enqueue(await repository.saved(entry))
        await sut.waitUntilIdle()

        #expect(repository.entries.first?.id == entry.id)
        #expect(repository.entries.first?.tags == ["walking", "tired"])
        #expect(repository.entries.first?.indexingStatus == .done)
    }

    @Test(.timeLimit(.minutes(1)))
    func marksTheEntryFailedWhenTheModelFails() async {
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(),
            indexer: MockEntryIndexer(returning: .failure(MockIndexerError())),
            repository: repository,
            live: LiveIndexing()
        )

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "Some note")))
        await sut.waitUntilIdle()

        #expect(repository.entries.first?.indexingStatus == .failed)
        #expect(repository.entries.first?.indexingFailure == .unexpected)
        #expect(repository.entries.first?.text == "Some note")
    }

    @Test(.timeLimit(.minutes(1)))
    func storesWhyTheModelGaveUp() async {
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(),
            indexer: MockEntryIndexer(returning: .failure(IndexingError.failed(.unsupportedLanguage))),
            repository: repository,
            live: LiveIndexing()
        )

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "Fahrt nach Hallstatt.")))
        await sut.waitUntilIdle()

        #expect(repository.entries.first?.indexingStatus == .failed)
        #expect(repository.entries.first?.indexingFailure == .unsupportedLanguage)
    }

    /// A model that is downloading or busy isn't the note's fault: the entry waits for the next launch.
    @Test(.timeLimit(.minutes(1)))
    func aTemporaryProblemLeavesTheEntryPendingForTheNextLaunch() async throws {
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(),
            indexer: MockEntryIndexer(returning: .failure(IndexingError.temporarilyUnavailable)),
            repository: repository,
            live: LiveIndexing()
        )

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "Some note")))
        await sut.waitUntilIdle()

        #expect(repository.entries.first?.indexingStatus == .pending)
        #expect(repository.entries.first?.indexingFailure == nil)
        #expect(try await repository.pendingEntries().map(\.text) == ["Some note"])
    }

    @Test(.timeLimit(.minutes(1)))
    func indexesOneAtATimeInSaveOrder() async {
        let indexer = MockEntryIndexer(returning: .success(EntryIndex(tags: ["t"], mood: nil)))
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(), indexer: indexer, repository: repository, live: LiveIndexing())

        for text in ["first", "second", "third"] {
            await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: text)))
        }
        await sut.waitUntilIdle()

        #expect(indexer.indexedTexts == ["first", "second", "third"])
        #expect(indexer.maxConcurrentCalls == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func addsContextBeforeTheModelSeesTheEntry() async {
        let context = EntryContext(
            coordinate: Coordinate(latitude: 35.24, longitude: 139.02),
            placeName: "Hakone, Kanagawa"
        )
        let indexer = MockEntryIndexer(returning: .success(EntryIndex(tags: ["ice cream"], mood: .happy)))
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(context: context),
            transcriber: StubTranscriber(), indexer: indexer, repository: repository, live: LiveIndexing())

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "Black ice cream!")))
        await sut.waitUntilIdle()

        #expect(indexer.receivedEntries.first?.placeName == "Hakone, Kanagawa")
        #expect(repository.entries.first?.coordinate == context.coordinate)
        #expect(repository.entries.first?.placeName == "Hakone, Kanagawa")
    }

    @Test(.timeLimit(.minutes(1)))
    func indexesEvenWithoutAnyContext() async {
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(),
            indexer: MockEntryIndexer(returning: .success(EntryIndex(tags: ["bus"], mood: nil))),
            repository: repository,
            live: LiveIndexing()
        )

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "Bus leaves at 9.")))
        await sut.waitUntilIdle()

        #expect(repository.entries.first?.placeName == nil)
        #expect(repository.entries.first?.indexingStatus == .done)
    }

    @Test(.timeLimit(.minutes(1)))
    func resumesPendingEntriesOldestFirstWithoutRefetchingContext() async throws {
        let repository = SpyEntryRepository()
        let older = Entry(tripID: UUID(), text: "older", createdAt: Date(timeIntervalSince1970: 100), placeName: "Bergen")
        let newer = Entry(tripID: UUID(), text: "newer", createdAt: Date(timeIntervalSince1970: 200))
        let done = Entry(tripID: UUID(), text: "done", tags: ["x"], indexingStatus: .done)
        for entry in [newer, done, older] { try await repository.save(entry) }
        let contextProvider = StubContextProvider(context: EntryContext(placeName: "Today's place"))
        let indexer = MockEntryIndexer(returning: .success(EntryIndex(tags: ["t"], mood: nil)))
        let sut = IndexingCoordinator(
            contextProvider: contextProvider,
            transcriber: StubTranscriber(), indexer: indexer, repository: repository, live: LiveIndexing())

        await sut.resumePendingEntries()
        await sut.waitUntilIdle()

        #expect(indexer.indexedTexts == ["older", "newer"])
        #expect(contextProvider.callCount == 0)
        #expect(repository.entries.first { $0.id == older.id }?.placeName == "Bergen")
        #expect(repository.entries.allSatisfy { $0.indexingStatus == .done })
    }

    @Test(.timeLimit(.minutes(1)))
    func transcribesAVoiceNoteBeforeTheModelSeesIt() async {
        let indexer = MockEntryIndexer(returning: .success(EntryIndex(tags: ["walking"], mood: .tired)))
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(result: .success("Walked twenty thousand steps")),
            indexer: indexer,
            repository: repository,
            live: LiveIndexing()
        )

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "", audioName: "note.m4a")))
        await sut.waitUntilIdle()

        #expect(indexer.receivedEntries.first?.transcript == "Walked twenty thousand steps")
        #expect(repository.entries.first?.transcript == "Walked twenty thousand steps")
        #expect(repository.entries.first?.indexingStatus == .done)
    }

    @Test(.timeLimit(.minutes(1)))
    func keepsTheVoiceNoteWhenTranscriptionFails() async {
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(result: .failure(MockIndexerError())),
            indexer: MockEntryIndexer(returning: .success(EntryIndex(tags: ["voice"], mood: nil))),
            repository: repository,
            live: LiveIndexing()
        )

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "", audioName: "note.m4a")))
        await sut.waitUntilIdle()

        #expect(repository.entries.first?.transcript == nil)
        #expect(repository.entries.first?.audioName == "note.m4a")
        #expect(repository.entries.first?.indexingStatus == .failed)
    }

    @Test(.timeLimit(.minutes(1)))
    func aVoiceNoteThatCouldNotBeTranscribedNeverReachesTheModel() async {
        let repository = SpyEntryRepository()
        let indexer = MockEntryIndexer(returning: .success(EntryIndex(tags: ["japan", "tokyo"], mood: nil)))
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(result: .failure(MockIndexerError())),
            indexer: indexer,
            repository: repository,
            live: LiveIndexing()
        )

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "", audioName: "note.m4a")))
        await sut.waitUntilIdle()

        #expect(indexer.receivedEntries.isEmpty)
        #expect(repository.entries.first?.tags.isEmpty == true)
        #expect(repository.entries.first?.indexingStatus == .failed)
        #expect(repository.entries.first?.indexingFailure == .noContent)
    }

    /// A voice note added later to a saved photo: transcribed, re-tagged with what was said, and still placed
    /// where the photo was taken rather than where the user is now.
    @Test(.timeLimit(.minutes(1)))
    func aReindexedMemoryIsTranscribedAndKeepsItsContext() async throws {
        let repository = SpyEntryRepository()
        let photo = Entry(tripID: UUID(), text: "", photoNames: ["garden.jpg"], placeName: "Kyoto", tags: ["garden"], indexingStatus: .done)
        let withVoice = photo.attachingVoiceNote(named: "note.m4a")
        try await repository.save(withVoice)
        let contextProvider = StubContextProvider(context: EntryContext(placeName: "Today's place"))
        let indexer = MockEntryIndexer(returning: .success(EntryIndex(tags: ["garden", "moss"], mood: nil)))
        let sut = IndexingCoordinator(
            contextProvider: contextProvider,
            transcriber: StubTranscriber(result: .success("The moss garden was so quiet")),
            indexer: indexer,
            repository: repository,
            live: LiveIndexing()
        )

        await sut.reindex(withVoice)
        await sut.waitUntilIdle()

        let stored = try #require(repository.entries.first)
        #expect(indexer.receivedEntries.first?.transcript == "The moss garden was so quiet")
        #expect(contextProvider.callCount == 0)
        #expect(stored.placeName == "Kyoto")
        #expect(stored.tags == ["garden", "moss"])
        #expect(stored.indexingStatus == .done)
    }

    @Test(.timeLimit(.minutes(1)))
    func aResumedVoiceNoteIsTranscribedToo() async throws {
        let repository = SpyEntryRepository()
        try await repository.save(Entry(tripID: UUID(), text: "", audioName: "note.m4a"))
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(result: .success("Ferry to Miyajima")),
            indexer: MockEntryIndexer(returning: .success(EntryIndex(tags: ["ferry"], mood: nil))),
            repository: repository,
            live: LiveIndexing()
        )

        await sut.resumePendingEntries()
        await sut.waitUntilIdle()

        #expect(repository.entries.first?.transcript == "Ferry to Miyajima")
    }

    /// Speech assets that can't download yet are no reason to give up on the note.
    @Test(.timeLimit(.minutes(1)))
    func aVoiceNoteStaysPendingWhileSpeechIsNotReady() async throws {
        let repository = SpyEntryRepository()
        let indexer = MockEntryIndexer(returning: .success(EntryIndex(tags: ["ferry"], mood: nil)))
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(result: .failure(IndexingError.temporarilyUnavailable)),
            indexer: indexer,
            repository: repository,
            live: LiveIndexing()
        )
        let note = Entry(tripID: UUID(), text: "", audioName: "note.m4a")

        await sut.enqueue(await repository.saved(note))
        await sut.waitUntilIdle()

        #expect(repository.entries.first?.indexingStatus == .pending)
        #expect(indexer.indexedTexts.isEmpty)
    }

    /// What is said in a video reaches the model next to its frames, and is stored for search.
    @Test(.timeLimit(.minutes(1)))
    func transcribesAVideoBeforeTheModelSeesIt() async {
        let indexer = MockEntryIndexer(returning: .success(EntryIndex(tags: ["ferry"], mood: nil)))
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(videoResult: .success("This is the ferry to Miyajima")),
            indexer: indexer,
            repository: repository,
            live: LiveIndexing()
        )

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "", videoName: "clip.mov")))
        await sut.waitUntilIdle()

        #expect(indexer.receivedEntries.first?.videoTranscript == "This is the ferry to Miyajima")
        #expect(repository.entries.first?.videoTranscript == "This is the ferry to Miyajima")
        #expect(repository.entries.first?.indexingStatus == .done)
    }

    /// A silent or unreadable video is still tagged from its frames, and marked as tried so a re-index skips it.
    @Test(.timeLimit(.minutes(1)))
    func aVideoThatCannotBeTranscribedIsStillIndexed() async {
        let indexer = MockEntryIndexer(returning: .success(EntryIndex(tags: ["waterfall"], mood: nil)))
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(videoResult: .failure(MockIndexerError())),
            indexer: indexer,
            repository: repository,
            live: LiveIndexing()
        )

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "", videoName: "clip.mov")))
        await sut.waitUntilIdle()

        #expect(indexer.receivedEntries.count == 1)
        #expect(repository.entries.first?.videoTranscript == "")
        #expect(repository.entries.first?.indexingStatus == .done)
    }

    /// Speech assets still downloading: the video waits for a later launch rather than losing its words.
    @Test(.timeLimit(.minutes(1)))
    func aVideoWaitsWhenSpeechIsNotReadyYet() async {
        let indexer = MockEntryIndexer(returning: .success(EntryIndex(tags: ["waterfall"], mood: nil)))
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(videoResult: .failure(IndexingError.temporarilyUnavailable)),
            indexer: indexer,
            repository: repository,
            live: LiveIndexing()
        )

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "", videoName: "clip.mov")))
        await sut.waitUntilIdle()

        #expect(indexer.receivedEntries.isEmpty)
        #expect(repository.entries.first?.videoTranscript == nil)
        #expect(repository.entries.first?.indexingStatus == .pending)
    }
}

/// Adds a note the first time it is asked, as the user does from the dock while the model looks at a fresh photo.
private final class NoteAddingIndexer: EntryIndexer {
    private let repository: SpyEntryRepository
    private let seen = Mutex<[String]>([])
    let coordinator = Mutex<IndexingCoordinator?>(nil)

    init(repository: SpyEntryRepository) {
        self.repository = repository
    }

    var indexedTexts: [String] { seen.withLock { $0 } }

    func index(_ entry: Entry, onPartial: @Sendable (EntryIndex) async -> Void) async throws -> EntryIndex {
        let isFirst = seen.withLock { texts in
            texts.append(entry.text)
            return texts.count == 1
        }
        if isFirst, let withNote = try await repository.update(entryID: entry.id, { $0 = $0.replacingNote(with: "So quiet up here") }) {
            await coordinator.withLock { $0 }?.reindex(withNote)
        }
        return EntryIndex(tags: [entry.text.isEmpty ? "onsen" : "quiet"], mood: nil)
    }
}

@Suite("IndexingCoordinator and notes added meanwhile")
struct IndexingCoordinatorConcurrentNoteTests {
    /// The first result describes the photo without the note: writing it would mark the memory done with tags that
    /// never heard the note, or put back the older copy. The note stays and the memory is indexed again with it.
    @Test(.timeLimit(.minutes(1)))
    func aNoteAddedWhileTheModelWorksIsKeptAndIndexedAgain() async throws {
        let repository = SpyEntryRepository()
        let indexer = NoteAddingIndexer(repository: repository)
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(context: EntryContext(placeName: "Hakone")),
            transcriber: StubTranscriber(),
            indexer: indexer,
            repository: repository,
            live: LiveIndexing()
        )
        indexer.coordinator.withLock { $0 = sut }

        await sut.enqueue(await repository.saved(Entry(tripID: UUID(), text: "", photoNames: ["onsen.jpg"])))
        await sut.waitUntilIdle()

        let stored = try #require(repository.entries.first)
        #expect(indexer.indexedTexts == ["", "So quiet up here"])
        #expect(stored.text == "So quiet up here")
        #expect(stored.placeName == "Hakone")
        #expect(stored.tags == ["quiet"])
        #expect(stored.indexingStatus == .done)
    }
}

@Suite("IndexingCoordinator and deletion")
struct IndexingCoordinatorDeletionTests {
    /// The user may delete a memory while it waits for the model; finishing its indexing must not bring it back.
    @Test(.timeLimit(.minutes(1)))
    func anEntryDeletedWhileQueuedStaysDeleted() async throws {
        let repository = SpyEntryRepository()
        let sut = IndexingCoordinator(
            contextProvider: StubContextProvider(),
            transcriber: StubTranscriber(),
            indexer: MockEntryIndexer(returning: .success(EntryIndex(tags: ["ramen"], mood: nil))),
            repository: repository,
            live: LiveIndexing()
        )
        let entry = await repository.saved(Entry(tripID: UUID(), text: "Ramen near the station"))

        await sut.enqueue(entry)
        try await repository.delete(entryID: entry.id)
        await sut.waitUntilIdle()

        #expect(repository.entries.isEmpty)
    }
}
