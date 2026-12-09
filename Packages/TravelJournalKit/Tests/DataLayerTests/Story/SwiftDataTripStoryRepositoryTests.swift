import Domain
import Foundation
import Testing
@testable import DataLayer

@Suite("SwiftDataTripStoryRepository")
struct SwiftDataTripStoryRepositoryTests {
    @Test func storesOneStoryPerTripAndReplacesIt() async throws {
        let sut = try JournalStore.inMemory().stories
        let tripID = UUID()
        let first = TripStory(
            tripID: tripID, title: "First", summary: "Short and good.",
            dayNames: [.init(day: 1, name: "Landing"), .init(day: 3, name: "Temples")],
            moments: [.init(entryIDs: [UUID(), UUID()], name: "Figure shopping")],
            highlights: [UUID()],
            writer: .onDevice, entryIDs: [UUID(), UUID()], createdAt: Date(timeIntervalSince1970: 100)
        )
        try await sut.save(first)
        #expect(try await sut.story(forTrip: tripID) == first)

        let second = TripStory(
            tripID: tripID, title: "Second", summary: "S", highlights: [],
            writer: .claude, entryIDs: [], createdAt: Date(timeIntervalSince1970: 200)
        )
        try await sut.save(second)

        #expect(try await sut.story(forTrip: tripID) == second)
        #expect(try await sut.story(forTrip: UUID()) == nil)
    }
}
