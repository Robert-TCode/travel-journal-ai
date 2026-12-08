import Domain
import Foundation
import Testing
@testable import Presentation

private struct ModelBusy: Error {}

@MainActor
@Suite("TripViewModel")
struct TripViewModelTests {
    private let trip = Trip(name: "Japan", startedAt: Date(timeIntervalSince1970: 1_795_000_000))
    private let entries = MockEntryRepository()
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func makeSUT(stories: TripStoryService = .stub(), trips: FakeTripRepository? = nil) -> TripViewModel {
        TripViewModel(trip: trip, dependencies: .test(entries: entries, trips: trips ?? FakeTripRepository(trips: [trip]), stories: stories))
    }

    private func observing(_ sut: TripViewModel, _ stored: [Entry]) async -> Task<Void, Never> {
        let task = Task { await sut.observeEntries() }
        entries.send(stored)
        while sut.entries.count != stored.count { await Task.yield() }
        return task
    }

    @Test(.timeLimit(.minutes(1)))
    func groupsEntriesByDayOldestFirstNumberedFromTheTripStart() async {
        let dayOne = Entry(tripID: trip.id, text: "Arrival", createdAt: Date(timeIntervalSince1970: 1_795_000_000), placeName: "Tokyo, Japan")
        let dayFour = Entry(tripID: trip.id, text: "Temple", createdAt: Date(timeIntervalSince1970: 1_795_000_000 + 3 * 86_400))
        let sut = makeSUT()
        let task = await observing(sut, [dayFour, dayOne])
        defer { task.cancel() }

        let days = sut.days(now: Date(timeIntervalSince1970: 1_795_000_000 + 3 * 86_400), calendar: calendar)

        // Days without memories still count, so "Day 4" here is "Day 4" everywhere.
        #expect(days.map(\.number) == [1, 4])
        #expect(days.map { $0.moments.flatMap(\.entries).map(\.text) } == [["Arrival"], ["Temple"]])
        #expect(days.map(\.isToday) == [false, true])
        #expect(days[0].detail?.hasSuffix("· Tokyo") == true)
        #expect(days[1].detail == "Today")
    }

    /// The recap names the day in the header; without a recap, the day's first place does.
    @Test(.timeLimit(.minutes(1)))
    func aRecapNamesItsDays() async {
        let ramen = Entry(tripID: trip.id, text: "Ramen", createdAt: Date(timeIntervalSince1970: 1_795_000_000), placeName: "Kyoto, Japan")
        let writer = StubStoryWriter(result: .success(TripStory.Draft(
            title: "Noodles", text: "You ate ramen.", dayNames: [.init(day: 1, name: "Noodle night")],
            highlights: [.init(entryID: ramen.id, caption: "Dinner")]
        )))
        let sut = makeSUT(stories: .stub(writer: writer))
        let task = await observing(sut, [ramen])
        defer { task.cancel() }

        await sut.makeRecap()

        #expect(sut.story?.title == "Noodles")
        #expect(sut.storyIsCurrent)
        #expect(sut.highlightCaptions == [ramen.id: "Dinner"])
        #expect(sut.days(now: .distantFuture, calendar: calendar).first?.detail?.hasSuffix("· Noodle night") == true)
        #expect(sut.places == ["Kyoto"])
    }

    /// An existing recap opens with the trip, no model call; a newer memory marks it outdated.
    @Test(.timeLimit(.minutes(1)))
    func aStoredRecapOpensAndIsMarkedOutdatedByNewEntries() async {
        let ramen = Entry(tripID: trip.id, text: "Ramen")
        let stored = TripStory(
            tripID: trip.id, title: "Earlier", text: "Text", highlights: [], writer: .onDevice,
            entryIDs: [ramen.id], createdAt: .now
        )
        let sut = makeSUT(stories: .stub(repository: InMemoryStoryRepository([stored])))
        let task = await observing(sut, [ramen])
        defer { task.cancel() }
        while sut.story == nil { await Task.yield() }
        #expect(sut.storyIsCurrent)

        entries.send([ramen, Entry(tripID: trip.id, text: "Temple")])
        while sut.storyIsCurrent { await Task.yield() }

        #expect(sut.story?.title == "Earlier")
    }

    @Test(arguments: [
        (TripStoryError.tooLong as any Error, TripStoryError.tooLong),
        (TripStoryError.notReady, .notReady),
        (TripStoryError.offline, .offline),
        (ModelBusy(), .unexpected),
    ] as [(any Error, TripStoryError)])
    func aFailedRecapSaysWhy(error: any Error, failure: TripStoryError) async {
        let sut = makeSUT(stories: .stub(writer: StubStoryWriter(result: .failure(error))))
        let task = await observing(sut, [Entry(tripID: trip.id, text: "Ramen")])
        defer { task.cancel() }

        await sut.makeRecap()

        #expect(sut.storyFailure == failure)
        #expect(sut.story == nil)
        #expect(!sut.isWritingStory)
    }

    /// The screen follows the stored trip, so ending it shows at once, without leaving.
    @Test(.timeLimit(.minutes(1)))
    func endingTheTripShowsOnTheOpenScreen() async {
        let trips = FakeTripRepository(trips: [trip])
        let sut = makeSUT(trips: trips)
        let task = Task { await sut.observeTrip() }
        defer { task.cancel() }

        #expect(await sut.endTrip())
        while sut.trip.isOngoing { await Task.yield() }

        #expect(trips.trips.first?.endedAt != nil)
        #expect(!sut.endFailed)
    }

    @Test func aTripThatFailsToEndStaysOngoingAndSaysSo() async {
        let sut = makeSUT(trips: FakeTripRepository(trips: [trip], failing: true))

        #expect(await sut.endTrip() == false)
        #expect(sut.endFailed)
        #expect(sut.trip.isOngoing)
    }

    @Test func aRenameThatFailsSaysSo() async {
        let sut = makeSUT(trips: FakeTripRepository(trips: [trip], failing: true))

        await sut.rename(to: "Japan & Korea")

        #expect(sut.renameFailed)
        #expect(sut.trip.name == "Japan")
    }

    @Test func renamingKeepsTheTripAndTrimsTheName() async {
        let trips = FakeTripRepository(trips: [trip])
        let sut = makeSUT(trips: trips)

        await sut.rename(to: "  Japan & Korea ")

        #expect(sut.trip.name == "Japan & Korea")
        #expect(trips.trips.map(\.name) == ["Japan & Korea"])
        #expect(!sut.renameFailed)
    }

    /// Clearing the field and confirming keeps the old name instead of showing an error.
    @Test func anEmptyNameKeepsTheOldOne() async {
        let trips = FakeTripRepository(trips: [trip])
        let sut = makeSUT(trips: trips)

        await sut.rename(to: "   ")

        #expect(sut.trip.name == "Japan")
        #expect(!sut.renameFailed)
    }
}

@Suite("Timeline grouping")
struct TimelineMomentTests {
    private let tripID = UUID()
    private let start = Date(timeIntervalSince1970: 1_795_000_000)

    private func photo(after minutes: Double, at coordinate: Coordinate? = nil, place: String? = nil) -> Entry {
        Entry(tripID: tripID, text: "", photoNames: ["p.jpg"], createdAt: start.addingTimeInterval(minutes * 60), coordinate: coordinate, placeName: place)
    }

    @Test func photosMinutesApartInOneSpotFormOneStack() {
        let spot = Coordinate(latitude: 35.2441, longitude: 139.0197)
        let moments = TimelineMoment.moments(of: [photo(after: 0, at: spot), photo(after: 4, at: spot), photo(after: 13, at: spot)])

        // The gap is measured from the previous photo, so a burst can run longer than ten minutes in all.
        #expect(moments.map(\.entries.count) == [3])
    }

    @Test func aLongPauseStartsANewMoment() {
        #expect(TimelineMoment.moments(of: [photo(after: 0), photo(after: 11)]).map(\.entries.count) == [1, 1])
    }

    /// About 300 m apart: within ten minutes, but a different place.
    @Test func photosAStreetApartStayApart() {
        let here = Coordinate(latitude: 35.0000, longitude: 135.0000)
        let there = Coordinate(latitude: 35.0027, longitude: 135.0000)

        #expect(TimelineMoment.moments(of: [photo(after: 0, at: here), photo(after: 2, at: there)]).count == 2)
    }

    @Test func withoutCoordinatesThePlaceNamesDecide() {
        let moments = TimelineMoment.moments(of: [photo(after: 0, place: "Kyoto"), photo(after: 1, place: "Kyoto"), photo(after: 2, place: "Nara")])

        #expect(moments.map(\.entries.count) == [2, 1])
    }

    /// Words make a moment of their own: a note or a voice note never hides inside a stack.
    @Test func memoriesWithWordsAreNeverStacked() {
        var captioned = photo(after: 1)
        captioned.text = "Black ice cream"
        var spoken = photo(after: 2)
        spoken.audioName = "voice.m4a"

        let moments = TimelineMoment.moments(of: [photo(after: 0), captioned, spoken, photo(after: 3)])

        #expect(moments.map(\.entries.count) == [1, 1, 1, 1])
    }
}

@Suite("Launch route")
struct LaunchRouteTests {
    @Test func anOngoingTripOpensOnTopOfTrips() {
        let japan = Trip(name: "Japan")
        let norway = Trip(name: "Norway", endedAt: .now)

        #expect(LaunchRoute.initialPath(for: [japan, norway]) == [TripRoute(trip: japan)])
    }

    @Test func withoutAnOngoingTripTheAppOpensOnTrips() {
        #expect(LaunchRoute.initialPath(for: [Trip(name: "Norway", endedAt: .now)]).isEmpty)
        #expect(LaunchRoute.initialPath(for: []).isEmpty)
    }

    /// A rename or the trip ending must not look like a new destination to the navigation stack.
    @Test func aTripRouteIsTheSameAfterTheTripChanges() {
        let japan = Trip(name: "Japan")
        var renamed = japan
        renamed.name = "Japan & Korea"
        renamed.endedAt = .now

        #expect(TripRoute(trip: japan) == TripRoute(trip: renamed))
        #expect(TripRoute(trip: japan).hashValue == TripRoute(trip: renamed).hashValue)
    }
}
