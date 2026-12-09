import DesignSystem
import Domain
import Foundation
import Observation

@MainActor @Observable
final class TripsViewModel {
    private let dependencies: AppDependencies
    private var trips: [Trip] = []
    private var entries: [Entry] = []

    private(set) var hasLoaded = false
    private(set) var summaries: [TripSummary] = []
    /// Each card is painted with the sky its trip saw most.
    private(set) var skies: [Trip.ID: Sky] = [:]

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    var canStartTrip: Bool {
        hasLoaded && !trips.contains(where: \.isOngoing)
    }

    func observeTrips() async {
        for await trips in await dependencies.trips.tripUpdates() {
            self.trips = trips
            hasLoaded = true
            refresh()
        }
    }

    func observeEntries() async {
        for await entries in await dependencies.entries.allEntryUpdates() {
            self.entries = entries
            refresh()
        }
    }

    /// The list updates from the store, so a failed deletion simply leaves the trip where it was.
    func delete(_ trip: Trip) async {
        let deletion = TripDeletion(
            trips: dependencies.trips,
            entries: dependencies.entries,
            media: dependencies.media,
            stories: dependencies.stories
        )
        try? await deletion.delete(trip)
    }

    private func refresh() {
        summaries = TripSummary.summaries(of: trips, entries: entries)
        skies = Dictionary(grouping: entries, by: \.tripID).mapValues { Sky.dominant(in: $0) }
    }
}
