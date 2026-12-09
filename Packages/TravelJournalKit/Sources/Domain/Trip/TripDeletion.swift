import Foundation

/// Deletes a trip for good: each memory with its files and search entry, then its recap, then the trip itself.
/// The trip goes last, so a failure partway leaves it on the list, where deleting it again finishes the job.
public struct TripDeletion: Sendable {
    private let trips: any TripRepository
    private let entries: any EntryRepository
    private let media: any MediaStore
    private let stories: TripStoryService

    public init(trips: any TripRepository, entries: any EntryRepository, media: any MediaStore, stories: TripStoryService) {
        self.trips = trips
        self.entries = entries
        self.media = media
        self.stories = stories
    }

    public func delete(_ trip: Trip) async throws {
        var updates = await entries.entryUpdates(tripID: trip.id).makeAsyncIterator()
        let memories = await updates.next() ?? []
        let entryDeletion = EntryDeletion(entries: entries, media: media)
        for memory in memories {
            try await entryDeletion.delete(memory)
        }
        try await stories.deleteStory(forTrip: trip.id)
        try await trips.delete(tripID: trip.id)
    }
}
