import Domain
import Foundation
import Testing
@testable import Presentation

private struct SearchFailed: Error {}

@MainActor
@Suite("Search")
struct SearchViewModelTests {
    private let japan = Trip(name: "Japan")
    private let norway = Trip(name: "Norway", endedAt: .now)
    private let entries = MockEntryRepository()

    private func makeSUT(searcher: any MemorySearcher, cloudSwitch: any CloudModelSwitch = OnDeviceOnly(), currentTripID: UUID? = nil) -> SearchViewModel {
        SearchViewModel(
            dependencies: .test(entries: entries, trips: FakeTripRepository(trips: [japan, norway]), searcher: searcher, cloudSwitch: cloudSwitch),
            currentTripID: currentTripID
        )
    }

    /// Starts observing and waits until the view model holds the given entries. Cancel the returned task when done.
    private func observing(_ sut: SearchViewModel, _ stored: [Entry]) async -> Task<Void, Never> {
        let task = Task {
            async let trips: Void = sut.observeTrips()
            async let entries: Void = sut.observeEntries()
            _ = await (trips, entries)
        }
        entries.send(stored)
        while sut.entries.count != stored.count { await Task.yield() }
        return task
    }

    @Test(.timeLimit(.minutes(1)))
    func showsTheFoundEntriesInTheSearchersOrder() async {
        let ramen = Entry(tripID: japan.id, text: "Ramen")
        let iceCream = Entry(tripID: japan.id, text: "Black ice cream")
        let sut = makeSUT(searcher: StubMemorySearcher(result: .success([iceCream.id, ramen.id])))
        let task = await observing(sut, [ramen, iceCream])
        defer { task.cancel() }

        sut.query = "black ice cream"
        await sut.submit()

        #expect(sut.state == .results([
            SearchResult(entry: iceCream, tripName: "Japan"),
            SearchResult(entry: ramen, tripName: "Japan"),
        ]))
    }

    @Test(.timeLimit(.minutes(1)))
    func nothingFoundIsAnEmptyResultNotAFailure() async {
        let sut = makeSUT(searcher: StubMemorySearcher(result: .success([])))
        let task = await observing(sut, [Entry(tripID: japan.id, text: "Ramen")])
        defer { task.cancel() }

        sut.query = "skiing"
        await sut.submit()

        #expect(sut.state == .results([]))
    }

    @Test func aSearcherErrorShowsFailed() async {
        let sut = makeSUT(searcher: StubMemorySearcher(result: .failure(SearchFailed())))

        sut.query = "ramen"
        await sut.submit()

        #expect(sut.state == .failed)
    }

    @Test func aBlankQueryClearsInsteadOfSearching() async {
        let sut = makeSUT(searcher: StubMemorySearcher(result: .failure(SearchFailed())))

        sut.query = "   "
        await sut.submit()

        #expect(sut.state == .idle)
        #expect(sut.query.isEmpty)
    }

    /// A result card follows its entry, e.g. tags that arrive after the search.
    @Test(.timeLimit(.minutes(1)))
    func resultsFollowChangesToTheirEntries() async {
        var ramen = Entry(tripID: japan.id, text: "Ramen")
        let sut = makeSUT(searcher: StubMemorySearcher(result: .success([ramen.id])))
        let task = await observing(sut, [ramen])
        defer { task.cancel() }
        sut.query = "ramen"
        await sut.submit()

        ramen.tags = ["ramen", "noodles"]
        entries.send([ramen])
        while sut.state != .results([SearchResult(entry: ramen, tripName: "Japan")]) { await Task.yield() }

        sut.clear()
        #expect(sut.state == .idle)
    }

    /// Editing the field after submitting must not leave the screen waiting forever.
    @Test(.timeLimit(.minutes(1)))
    func anAnswerArrivesEvenIfTheFieldWasEditedMeanwhile() async {
        let ramen = Entry(tripID: japan.id, text: "Ramen")
        let searcher = GatedMemorySearcher()
        let sut = makeSUT(searcher: searcher)
        let task = await observing(sut, [ramen])
        defer { task.cancel() }

        sut.query = "ramen"
        let searching = Task { await sut.submit() }
        while await searcher.pendingCount == 0 { await Task.yield() }
        sut.query = "ramen noodles"
        await searcher.release(with: .success([ramen.id]))
        await searching.value

        #expect(sut.state == .results([SearchResult(entry: ramen, tripName: "Japan")]))
    }

    /// An older search finishing late, with a result or an error, never replaces the newer one.
    @Test(.timeLimit(.minutes(1)))
    func onlyTheLatestSearchChangesTheScreen() async {
        let ramen = Entry(tripID: japan.id, text: "Ramen")
        let searcher = GatedMemorySearcher()
        let sut = makeSUT(searcher: searcher)
        let task = await observing(sut, [ramen])
        defer { task.cancel() }

        sut.query = "temple"
        let first = Task { await sut.submit() }
        while await searcher.pendingCount == 0 { await Task.yield() }
        sut.query = "ramen"
        let second = Task { await sut.submit() }
        while await searcher.pendingCount < 2 { await Task.yield() }

        await searcher.release(with: .failure(SearchFailed()))
        await first.value
        #expect(sut.state == .searching)

        await searcher.release(with: .success([ramen.id]))
        await second.value
        #expect(sut.state == .results([SearchResult(entry: ramen, tripName: "Japan")]))
    }

    @Test(.timeLimit(.minutes(1)))
    func clearingDuringASearchStaysClear() async {
        let searcher = GatedMemorySearcher()
        let sut = makeSUT(searcher: searcher)

        sut.query = "ramen"
        let searching = Task { await sut.submit() }
        while await searcher.pendingCount == 0 { await Task.yield() }
        sut.clear()
        await searcher.release(with: .success([UUID()]))
        await searching.value

        #expect(sut.state == .idle)
    }

    /// The results say which model found them, read when the search starts so a flip mid-search can't mislabel them.
    @Test(.timeLimit(.minutes(1)))
    func resultsSayWhenClaudeFoundThem() async {
        let toggle = FixedCloudSwitch(usesCloud: true)
        let sut = makeSUT(searcher: StubMemorySearcher(), cloudSwitch: toggle)

        sut.query = "ice cream"
        await sut.submit()
        #expect(sut.searchedWithCloud)

        toggle.usesCloud = false
        await sut.submit()
        #expect(!sut.searchedWithCloud)
    }

    /// Opened from a trip, that trip's results come first; the rest keep the searcher's order after them.
    @Test(.timeLimit(.minutes(1)))
    func theCurrentTripsResultsComeFirst() async {
        let fjord = Entry(tripID: norway.id, text: "Fjord view")
        let temple = Entry(tripID: japan.id, text: "Temple view")
        let sut = makeSUT(searcher: StubMemorySearcher(result: .success([fjord.id, temple.id])), currentTripID: japan.id)
        let task = await observing(sut, [fjord, temple])
        defer { task.cancel() }

        sut.query = "views"
        await sut.submit()

        #expect(sut.state == .results([
            SearchResult(entry: temple, tripName: "Japan"),
            SearchResult(entry: fjord, tripName: "Norway"),
        ]))
    }
}
