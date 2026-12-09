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
            title: "Noodles", dayNames: [.init(day: 1, name: "Noodle night")],
            highlights: [ramen.id]
        )))
        let sut = makeSUT(stories: .stub(writer: writer))
        let task = await observing(sut, [ramen])
        defer { task.cancel() }

        await sut.makeRecap()

        #expect(sut.story?.title == "Noodles")
        #expect(sut.storyIsCurrent)
        #expect(sut.starredEntryIDs == [ramen.id])
        #expect(sut.days(now: .distantFuture, calendar: calendar).first?.detail?.hasSuffix("· Noodle night") == true)
        #expect(sut.places == ["Kyoto"])
    }

    /// An existing recap opens with the trip, no model call; a newer memory marks it outdated.
    @Test(.timeLimit(.minutes(1)))
    func aStoredRecapOpensAndIsMarkedOutdatedByNewEntries() async {
        let ramen = Entry(tripID: trip.id, text: "Ramen")
        let stored = TripStory(
            tripID: trip.id, title: "Earlier", summary: "S", highlights: [], writer: .onDevice,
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

    private func photo(after minutes: Double, at coordinate: Coordinate? = nil, place: String? = nil, tags: [String] = []) -> Entry {
        Entry(tripID: tripID, text: "", photoNames: ["p.jpg"], createdAt: start.addingTimeInterval(minutes * 60), coordinate: coordinate, placeName: place, tags: tags)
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

    /// Words without a shared topic stay a moment of their own: a note never hides among unrelated photos.
    @Test func memoriesWithWordsAndNoSharedTopicAreNotStacked() {
        var captioned = photo(after: 1, tags: ["ice cream"])
        captioned.text = "Black ice cream"
        var spoken = photo(after: 2, tags: ["volcano"])
        spoken.audioName = "voice.m4a"

        let moments = TimelineMoment.moments(of: [photo(after: 0, tags: ["steam"]), captioned, spoken, photo(after: 3)])

        #expect(moments.map(\.entries.count) == [1, 1, 1, 1])
    }

    /// Two photos of figures and a voice note about them, in one shop over twenty minutes: one moment.
    @Test func memoriesOnOneTopicInOnePlaceFormOneStack() {
        var spoken = photo(after: 12, place: "Nakano", tags: ["figures", "excited"])
        spoken.audioName = "voice.m4a"
        let moments = TimelineMoment.moments(of: [
            photo(after: 0, place: "Nakano", tags: ["figures", "shop"]),
            spoken,
            photo(after: 25, place: "Nakano", tags: ["anime", "figures"]),
        ])

        #expect(moments.map(\.entries.count) == [3])
    }

    /// Only a mood or the place itself in common says nothing about the topic.
    @Test func aSharedMoodOrPlaceWordIsNotATopic() {
        var ramen = photo(after: 0, place: "Shinjuku", tags: ["ramen", "shinjuku", "happy"])
        ramen.text = "Best ramen"
        var arcade = photo(after: 15, place: "Shinjuku", tags: ["arcade", "shinjuku", "happy"])
        arcade.text = "Lost at the claw machine"

        #expect(TimelineMoment.moments(of: [ramen, arcade]).count == 2)
    }

    /// From the iPhone: the model tagged one "figures" and the next "figure".
    @Test func pluralsAndMultiWordTagsShareATopic() {
        var spoken = photo(after: 0, place: "Nakano", tags: ["secondhand", "figures"])
        spoken.audioName = "voice.m4a"
        var noted = photo(after: 20, place: "Nakano", tags: ["thousand yen", "figure"])
        noted.text = "Ryuk and L for a thousand yen each"
        var dinner = photo(after: 0, place: "Ginza", tags: ["seared salmon"])
        dinner.text = "Sushi"
        var seconds = photo(after: 20, place: "Ginza", tags: ["salmon", "tuna"])
        seconds.text = "Seconds"

        #expect(TimelineMoment.moments(of: [spoken, noted]).count == 1)
        #expect(TimelineMoment.moments(of: [dinner, seconds]).count == 1)
    }

    @Test func theSameLandmarkIsASharedTopic() {
        var first = photo(after: 0, place: "Nakano", tags: ["secondhand"])
        first.landmark = "Nakano Broadway"
        first.text = "Four floors of old toys"
        var second = photo(after: 25, place: "Nakano", tags: ["ryuk"])
        second.landmark = "Nakano Broadway"
        second.text = "Ryuk for a thousand yen"

        #expect(TimelineMoment.moments(of: [first, second]).count == 1)
    }

    /// From the iPhone: "workshop, sparks" and "blade" share no word, but it is one visit in one spot.
    @Test func memoriesInTheVerySameSpotJoinWithoutATopic() {
        let forge = Coordinate(latitude: 35.0088, longitude: 135.4784)
        var sparks = photo(after: 0, at: forge, tags: ["workshop", "sparks"])
        sparks.text = "A smithy out in the hills"
        var blade = photo(after: 15, at: forge, tags: ["blade"])
        blade.text = "My turn at the anvil"
        var later = photo(after: 31, at: forge, tags: ["dinner"])
        later.text = "Dinner"

        #expect(TimelineMoment.moments(of: [sparks, blade, later]).map(\.entries.count) == [2, 1])
    }

    /// The recap's moments stack as named; the rules still group what lies around them.
    @Test func theRecapsMomentsStackFirstAndTheRulesGroupTheRest() {
        var note = photo(after: 2)
        note.text = "Ryuk for a thousand yen"
        let entries = [photo(after: 0), note, photo(after: 40), photo(after: 42)]
        let named = [TripStory.Moment(entryIDs: [entries[0].id, entries[1].id], name: "Figure shopping")]

        let moments = TimelineMoment.moments(of: entries, named: named)

        #expect(moments.map(\.entries.count) == [2, 2])
        #expect(moments.map(\.name) == ["Figure shopping", nil])
    }

    @Test func aSharedTopicStillNeedsTheSamePlaceAndTime() {
        let topic = ["temple"]
        #expect(TimelineMoment.moments(of: [photo(after: 0, place: "Kyoto", tags: topic), photo(after: 5, place: "Nara", tags: topic)]).count == 2)
        #expect(TimelineMoment.moments(of: [photo(after: 0, tags: topic), photo(after: 31, tags: topic)]).count == 2)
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
