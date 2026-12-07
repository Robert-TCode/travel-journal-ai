import Domain
import Foundation
import Testing
@testable import Presentation

@MainActor
@Suite("EntryDetailViewModel ask")
struct EntryDetailAskTests {
    private let entries = MockEntryRepository()
    private let japan = Trip(name: "Japan")

    private func makeSUT(
        showing entry: Entry? = nil,
        answerer: StubMemoryAnswerer? = StubMemoryAnswerer(),
        usesCloud: Bool = true,
        entries: MockEntryRepository? = nil
    ) async -> (EntryDetailViewModel, Task<Void, Never>) {
        let entry = entry ?? Entry(tripID: japan.id, text: "Black ice cream", tags: ["ice cream"], indexingStatus: .done)
        let entries = entries ?? self.entries
        let trips = FakeTripRepository(trips: [japan])
        let sut = EntryDetailViewModel(route: EntryRoute(entryID: entry.id, tripID: entry.tripID), dependencies: AppDependencies(
            availability: MockAvailabilityService(),
            entries: entries,
            trips: trips,
            tripLifecycle: TripLifecycle(repository: trips),
            indexingQueue: MockIndexingQueue(),
            context: StubContextProvider(),
            media: MockMediaStore(),
            recorder: MockVoiceRecorder(),
            liveIndexing: LiveIndexing(),
            searcher: StubMemorySearcher(),
            stories: .stub(),
            cloudSwitch: FixedCloudSwitch(usesCloud: usesCloud),
            answerer: answerer
        ))
        let task = Task { await sut.observeEntry() }
        entries.send([entry])
        while sut.entry == nil { await Task.yield() }
        return (sut, task)
    }

    /// Asking costs money, so the section only exists while the developer switch says Claude.
    @Test(.timeLimit(.minutes(1)))
    func askingIsHiddenWhileTheSwitchIsOff() async {
        let (sut, observing) = await makeSUT(usesCloud: false)
        defer { observing.cancel() }

        #expect(!sut.canAsk)
    }

    @Test(.timeLimit(.minutes(1)))
    func askingIsHiddenWithoutACloudModel() async {
        let (sut, observing) = await makeSUT(answerer: nil)
        defer { observing.cancel() }

        #expect(!sut.canAsk)
    }

    @Test(.timeLimit(.minutes(1)))
    func showsTheAnswerAndPassesTheTripName() async {
        let answerer = StubMemoryAnswerer()
        let (sut, observing) = await makeSUT(answerer: answerer)
        defer { observing.cancel() }

        sut.question = "  Why is it black? "
        await sut.ask()

        #expect(sut.answer?.question == "Why is it black?")
        #expect(sut.answer?.text == "It's black from volcanic charcoal.")
        #expect(answerer.questions.map(\.tripName) == ["Japan"])
        #expect(entries.savedEntries.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func anEmptyQuestionIsNotSent() async {
        let answerer = StubMemoryAnswerer()
        let (sut, observing) = await makeSUT(answerer: answerer)
        defer { observing.cancel() }

        sut.question = "   "
        await sut.ask()

        #expect(answerer.questions.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func aFailureIsKeptForTheScreenToExplain() async {
        let (sut, observing) = await makeSUT(answerer: StubMemoryAnswerer(.failure(.offline)))
        defer { observing.cancel() }

        sut.question = "Why?"
        await sut.ask()

        #expect(sut.askFailure == .offline)
        #expect(sut.answer == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func savingKeepsTheAnswerOnTheMemoryAndClearsTheField() async {
        let (sut, observing) = await makeSUT()
        defer { observing.cancel() }

        sut.question = "Why is it black?"
        await sut.ask()
        await sut.saveAnswer()

        #expect(entries.savedEntries.first?.savedAnswers.map(\.text) == ["It's black from volcanic charcoal."])
        #expect(entries.savedEntries.first?.text == "Black ice cream")
        #expect(sut.answer == nil)
        #expect(sut.question.isEmpty)
    }

    /// Indexing would save its own copy of the memory afterwards and drop the answer.
    @Test(.timeLimit(.minutes(1)))
    func cannotSaveWhileTheMemoryIsStillBeingTagged() async {
        let pending = Entry(tripID: japan.id, text: "Black ice cream", indexingStatus: .pending)
        let (sut, observing) = await makeSUT(showing: pending)
        defer { observing.cancel() }

        sut.question = "Why?"
        await sut.ask()
        await sut.saveAnswer()

        #expect(!sut.canSaveAnswer)
        #expect(entries.savedEntries.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func aFailedSaveKeepsTheAnswerToRetry() async {
        let (sut, observing) = await makeSUT(entries: MockEntryRepository(failing: true))
        defer { observing.cancel() }

        sut.question = "Why?"
        await sut.ask()
        await sut.saveAnswer()

        #expect(sut.saveAnswerFailed)
        #expect(sut.answer != nil)
    }
}
