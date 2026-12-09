import Domain
import Foundation

/// Opens a trip. Equal by ID, so a rename or the trip ending doesn't make the open screen look like a new destination.
struct TripRoute: Hashable {
    let trip: Trip

    static func == (lhs: TripRoute, rhs: TripRoute) -> Bool { lhs.trip.id == rhs.trip.id }
    func hash(into hasher: inout Hasher) { hasher.combine(trip.id) }
}

/// Opens a memory. Carries IDs, not the entry, so the detail screen follows the stored entry as it changes.
struct EntryRoute: Hashable {
    let entryID: UUID
    let tripID: UUID

    init(entryID: UUID, tripID: UUID) {
        self.entryID = entryID
        self.tripID = tripID
    }

    init(_ entry: Entry) {
        self.init(entryID: entry.id, tripID: entry.tripID)
    }
}

/// The memories of one moment on the timeline, opened at one of them and swiped through in order.
struct MomentRoute: Hashable {
    let entryIDs: [UUID]
    let tripID: UUID
    let selectedID: UUID
}

enum LaunchRoute {
    /// With a trip under way, the app opens straight into it, with Trips underneath for the back gesture.
    static func initialPath(for trips: [Trip]) -> [TripRoute] {
        trips.first(where: \.isOngoing).map { [TripRoute(trip: $0)] } ?? []
    }
}
