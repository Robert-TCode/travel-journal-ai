import Domain
import Foundation
import Testing
@testable import Presentation

@MainActor
@Suite("Start a trip")
struct StartTripViewModelTests {
    @Test func suggestsTheCityAsTheName() async {
        let sut = StartTripViewModel(dependencies: .test(context: StubContextProvider(context: EntryContext(placeName: "Kyoto, Japan"))))

        await sut.suggestName()

        #expect(sut.name == "Kyoto")
    }

    @Test func neverOverwritesATypedName() async {
        let sut = StartTripViewModel(dependencies: .test(context: StubContextProvider(context: EntryContext(placeName: "Kyoto, Japan"))))
        sut.name = "Japan"

        await sut.suggestName()

        #expect(sut.name == "Japan")
    }

    /// Unknown location: the field stays empty rather than holding a made-up default.
    @Test func unknownLocationLeavesTheNameEmpty() async {
        let sut = StartTripViewModel(dependencies: .test())

        await sut.suggestName()

        #expect(sut.name.isEmpty)
        #expect(!sut.canStart)
    }

    @Test func startingReturnsTheOngoingTrip() async {
        let trips = FakeTripRepository()
        let sut = StartTripViewModel(dependencies: .test(trips: trips))
        sut.name = "Japan"

        let trip = await sut.start()

        #expect(trip?.name == "Japan")
        #expect(trip?.isOngoing == true)
        #expect(trips.trips == [trip].compactMap { $0 })
    }

    /// At most one trip under way: a second start fails and says so.
    @Test func aSecondOngoingTripCannotStart() async {
        let sut = StartTripViewModel(dependencies: .test(trips: FakeTripRepository(trips: [Trip(name: "Japan")])))
        sut.name = "Norway"

        let trip = await sut.start()

        #expect(trip == nil)
        #expect(sut.failed)
    }
}
