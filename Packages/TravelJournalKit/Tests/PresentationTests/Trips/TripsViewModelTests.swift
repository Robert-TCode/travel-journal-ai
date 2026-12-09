import DesignSystem
import Domain
import Foundation
import Testing
@testable import Presentation

@MainActor
@Suite("TripsViewModel")
struct TripsViewModelTests {
    @Test(.timeLimit(.minutes(1)))
    func summarizesEachTripWithItsEntries() async {
        let japan = Trip(name: "Japan")
        let trips = FakeTripRepository(trips: [japan])
        let entries = MockEntryRepository()
        let sut = TripsViewModel(dependencies: AppDependencies(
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
            stories: .stub()
        ))
        let observingTrips = Task { await sut.observeTrips() }
        let observingEntries = Task { await sut.observeEntries() }
        defer { observingTrips.cancel(); observingEntries.cancel() }

        let ramen = Entry(tripID: japan.id, text: "ramen", weather: .rainy, tags: ["ramen"])
        entries.send([ramen])
        while sut.summaries.first?.memoryCount != 1 { await Task.yield() }

        #expect(sut.hasLoaded)
        #expect(sut.summaries.first?.topTags == ["ramen"])
        #expect(sut.skies[japan.id] == Sky(entry: ramen))
    }

    /// One trip at a time: "Start a trip" is offered only when none is under way.
    @Test(.timeLimit(.minutes(1)))
    func offersStartingATripOnlyWhenNoneIsOngoing() async {
        let trips = FakeTripRepository(trips: [Trip(name: "Norway", endedAt: .now)])
        let lifecycle = TripLifecycle(repository: trips)
        let sut = TripsViewModel(dependencies: .test(trips: trips))
        let observing = Task { await sut.observeTrips() }
        defer { observing.cancel() }
        while !sut.hasLoaded { await Task.yield() }
        #expect(sut.canStartTrip)

        _ = try? await lifecycle.start(named: "Japan")
        while sut.canStartTrip { await Task.yield() }
        #expect(!sut.canStartTrip)
    }

    @Test(.timeLimit(.minutes(1)))
    func aFailedDeletionIsReportedAndKeepsTheTrip() async {
        let japan = Trip(name: "Japan", endedAt: .now)
        let trips = FakeTripRepository(trips: [japan], failing: true)
        let entries = MockEntryRepository()
        let sut = TripsViewModel(dependencies: AppDependencies(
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
            stories: .stub()
        ))
        entries.send([])

        await sut.delete(japan)

        #expect(sut.deletionFailed)
        #expect(trips.trips == [japan])
    }
}
