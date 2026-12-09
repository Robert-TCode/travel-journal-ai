import Domain
import Foundation
import Synchronization
import Testing

private final class SpyMediaStore: MediaStore {
    private let deleted = Mutex<[String]>([])
    var deletedNames: [String] { deleted.withLock { $0 } }

    func storePhoto(_ data: Data) async throws -> String { "" }
    func photoURL(named name: String) -> URL { URL(filePath: "/\(name)") }
    func deletePhoto(named name: String) async { deleted.withLock { $0.append(name) } }
    func storeAudio(copyingFrom url: URL) async throws -> String { "" }
    func audioURL(named name: String) -> URL { URL(filePath: "/\(name)") }
    func deleteAudio(named name: String) async { deleted.withLock { $0.append(name) } }
    func storeVideo(copyingFrom url: URL) async throws -> String { "" }
    func videoURL(named name: String) -> URL { URL(filePath: "/\(name)") }
    func deleteVideo(named name: String) async { deleted.withLock { $0.append(name) } }
}

private actor StoryStore: TripStoryRepository {
    private var stories: [UUID: TripStory] = [:]
    func story(forTrip tripID: UUID) -> TripStory? { stories[tripID] }
    func save(_ story: TripStory) { stories[story.tripID] = story }
    func delete(forTrip tripID: UUID) { stories[tripID] = nil }
}

private struct UnusedWriter: TripStoryWriter {
    var writer: TripStory.Writer { .onDevice }
    func write(trip: Trip, entries: [Entry]) async throws -> TripStory.Draft { throw TripStoryError.noEntries }
}

@Suite("Trip deletion")
struct TripDeletionTests {
    private let japan = Trip(name: "Japan", startedAt: .now.addingTimeInterval(-86_400), endedAt: .now)
    private let lisbon = Trip(name: "Lisbon", startedAt: .now.addingTimeInterval(-86_400), endedAt: .now)
    private let entries = SpyEntryRepository()
    private let media = SpyMediaStore()
    private let storyStore = StoryStore()

    private func sut(trips: FakeTripRepository) -> TripDeletion {
        TripDeletion(trips: trips, entries: entries, media: media, stories: TripStoryService(writer: UnusedWriter(), repository: storyStore))
    }

    private func story(for trip: Trip) -> TripStory {
        TripStory(tripID: trip.id, title: "", summary: "S", highlights: [], writer: .onDevice, entryIDs: [], createdAt: .now)
    }

    @Test("removes the trip, its memories with their files, and its recap")
    func deletesEverythingOfTheTrip() async throws {
        let trips = FakeTripRepository(trips: [japan, lisbon])
        try await entries.save(Entry(tripID: japan.id, text: "Ramen", photoNames: ["ramen.jpg"]))
        try await entries.save(Entry(tripID: japan.id, text: "", audioName: "note.m4a"))
        try await storyStore.save(story(for: japan))

        try await sut(trips: trips).delete(japan)

        #expect(trips.trips.map(\.id) == [lisbon.id])
        #expect(entries.entries.isEmpty)
        #expect(Set(media.deletedNames) == ["ramen.jpg", "note.m4a"])
        #expect(await storyStore.story(forTrip: japan.id) == nil)
    }

    @Test("leaves other trips' memories and recaps alone")
    func keepsOtherTrips() async throws {
        let trips = FakeTripRepository(trips: [japan, lisbon])
        try await entries.save(Entry(tripID: lisbon.id, text: "Fado", photoNames: ["fado.jpg"]))
        try await storyStore.save(story(for: lisbon))

        try await sut(trips: trips).delete(japan)

        #expect(entries.entries.map(\.text) == ["Fado"])
        #expect(media.deletedNames.isEmpty)
        #expect(await storyStore.story(forTrip: lisbon.id) != nil)
    }
}
