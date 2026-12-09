import Foundation
import Synchronization
import Testing
import Domain

/// Counts its calls: every call is a model call the user may pay for.
private final class StoryWriterStub: TripStoryWriter {
    let draft: @Sendable (_ entries: [Entry]) -> TripStory.Draft
    private let calls = Mutex(0)

    init(draft: @escaping @Sendable (_ entries: [Entry]) -> TripStory.Draft) {
        self.draft = draft
    }

    var callCount: Int { calls.withLock { $0 } }
    var writer: TripStory.Writer { .claude }

    func write(trip: Trip, entries: [Entry]) async throws -> TripStory.Draft {
        calls.withLock { $0 += 1 }
        return draft(entries)
    }
}

private actor StoryStore: TripStoryRepository {
    private(set) var saved: [TripStory] = []

    func story(forTrip tripID: UUID) -> TripStory? { saved.last { $0.tripID == tripID } }
    func save(_ story: TripStory) { saved.append(story) }
    func delete(forTrip tripID: UUID) { saved.removeAll { $0.tripID == tripID } }
}

@Suite("Trip story")
struct TripStoryServiceTests {
    private let trip = Trip(name: "Japan")
    private let store = StoryStore()
    private let date = Date(timeIntervalSince1970: 1_000)

    private func makeSUT(_ writer: StoryWriterStub) -> TripStoryService {
        TripStoryService(writer: writer, repository: store, now: { [date] in date })
    }

    private func makeSUT(_ draft: @escaping @Sendable ([Entry]) -> TripStory.Draft) -> TripStoryService {
        makeSUT(StoryWriterStub(draft: draft))
    }

    private static func anyDraft(_ entries: [Entry]) -> TripStory.Draft {
        TripStory.Draft(title: "T", summary: "S", highlights: [])
    }

    @Test func writesOldestFirstAndKeepsOnlyHighlightsOfRealEntries() async throws {
        let ramen = Entry(tripID: trip.id, text: "Ramen", createdAt: Date(timeIntervalSince1970: 200))
        let temple = Entry(tripID: trip.id, text: "Temple", createdAt: Date(timeIntervalSince1970: 100))
        let sut = makeSUT { entries in
            #expect(entries.map(\.text) == ["Temple", "Ramen"])
            return TripStory.Draft(title: "Japan", summary: "S", highlights: [ramen.id, UUID(), ramen.id])
        }

        let story = try await sut.writeStory(for: trip, entries: [ramen, temple])

        #expect(story.highlights == [ramen.id])
        #expect(story.writer == .claude)
        #expect(story.createdAt == date)
        #expect(story.entryIDs == [ramen.id, temple.id])
        #expect(await store.saved == [story])
    }

    /// Tags arriving after indexing, or an edited note, aren't worth a new cloud call.
    @Test func editsToKnownEntriesKeepTheStoryCurrent() async throws {
        var ramen = Entry(tripID: trip.id, text: "Ramen", tags: ["ramen"])
        let sut = makeSUT(Self.anyDraft)
        _ = try await sut.writeStory(for: trip, entries: [ramen])

        ramen.tags.append("noodles")
        ramen.text = "Ramen near the station"

        #expect(await sut.storedStory(for: trip, entries: [ramen])?.isCurrent == true)
    }

    @Test func aNewEntryMakesTheStoryOutdated() async throws {
        let ramen = Entry(tripID: trip.id, text: "Ramen")
        let sut = makeSUT(Self.anyDraft)
        _ = try await sut.writeStory(for: trip, entries: [ramen])

        #expect(await sut.storedStory(for: trip, entries: [ramen, Entry(tripID: trip.id, text: "Temple")])?.isCurrent == false)
    }

    /// The service itself refuses, so no screen or future caller can spend tokens on the same story twice.
    @Test func aCurrentStoryIsReturnedWithoutCallingTheModel() async throws {
        var ramen = Entry(tripID: trip.id, text: "Ramen")
        let writer = StoryWriterStub(draft: Self.anyDraft)
        let sut = makeSUT(writer)
        let first = try await sut.writeStory(for: trip, entries: [ramen])

        ramen.tags = ["ramen"]
        let second = try await sut.writeStory(for: trip, entries: [ramen])

        #expect(second == first)
        #expect(writer.callCount == 1)
        #expect(await store.saved.count == 1)
    }

    @Test func aNewEntryAllowsANewStory() async throws {
        let ramen = Entry(tripID: trip.id, text: "Ramen")
        let temple = Entry(tripID: trip.id, text: "Temple")
        let writer = StoryWriterStub(draft: Self.anyDraft)
        let sut = makeSUT(writer)
        _ = try await sut.writeStory(for: trip, entries: [ramen])

        let updated = try await sut.writeStory(for: trip, entries: [ramen, temple])

        #expect(writer.callCount == 2)
        #expect(updated.entryIDs == [ramen.id, temple.id])
    }

    @Test func aTripWithoutStoryHasNothingStored() async {
        let sut = makeSUT { _ in TripStory.Draft(title: "", summary: "S", highlights: []) }

        #expect(await sut.storedStory(for: trip, entries: []) == nil)
    }

    @Test func aTripWithoutEntriesHasNoStoryToTell() async {
        let sut = makeSUT { _ in TripStory.Draft(title: "", summary: "S", highlights: []) }

        await #expect(throws: TripStoryError.noEntries) {
            try await sut.writeStory(for: trip, entries: [])
        }
    }

    /// A day name must label a day that has memories, once.
    @Test func keepsOnlyOneNamePerDayThatHasMemories() async throws {
        let trip = Trip(name: "Japan", startedAt: Date(timeIntervalSince1970: 0))
        let entries = [
            Entry(tripID: trip.id, text: "Arrival", createdAt: Date(timeIntervalSince1970: 60)),
            Entry(tripID: trip.id, text: "Temple", createdAt: Date(timeIntervalSince1970: 3 * 86_400 + 60)),
        ]
        let sut = makeSUT { _ in
            TripStory.Draft(title: "T", summary: "S", dayNames: [
                .init(day: 1, name: "Landing"), .init(day: 2, name: "No memories"),
                .init(day: 4, name: "Temples"), .init(day: 4, name: "Again"),
            ], highlights: [])
        }

        let story = try await sut.writeStory(for: trip, entries: entries)

        #expect(story.dayNames == [.init(day: 1, name: "Landing"), .init(day: 4, name: "Temples")])
        #expect(story.name(ofDay: 4) == "Temples")
    }

    /// A moment must be what the timeline can stack: entries in a row on one day, each in one moment only.
    @Test func keepsOnlyMomentsTheTimelineCanStack() async throws {
        let trip = Trip(name: "Japan", startedAt: Date(timeIntervalSince1970: 1_795_000_000))
        let day1 = (0..<3).map { Entry(tripID: trip.id, text: "a\($0)", createdAt: trip.startedAt.addingTimeInterval(Double($0) * 60)) }
        let day2 = Entry(tripID: trip.id, text: "b", createdAt: trip.startedAt.addingTimeInterval(86_400))
        let sut = makeSUT { _ in
            TripStory.Draft(title: "T", summary: "S", moments: [
                .init(entryIDs: [day1[0].id, day1[2].id], name: "Gap"),
                .init(entryIDs: [day1[2].id, day2.id], name: "Two days"),
                .init(entryIDs: [day1[1].id], name: "Alone"),
                .init(entryIDs: [day1[1].id, day1[0].id], name: " Figure shopping "),
                .init(entryIDs: [day1[1].id, day1[2].id], name: "Overlaps"),
            ], highlights: [])
        }

        let story = try await sut.writeStory(for: trip, entries: day1 + [day2])

        #expect(story.moments == [.init(entryIDs: [day1[0].id, day1[1].id], name: "Figure shopping")])
    }

    /// A recap stored before it had a sentence is offered for an update, and the update calls the model.
    @Test func aRecapInTheEarlierFormatIsRewritten() async throws {
        let ramen = Entry(tripID: trip.id, text: "Ramen", createdAt: Date(timeIntervalSince1970: 100))
        try await store.save(TripStory(tripID: trip.id, title: "Old", highlights: [], writer: .onDevice, entryIDs: [ramen.id], createdAt: .now))
        let sut = makeSUT { _ in TripStory.Draft(title: "New", summary: "You ate ramen.", highlights: []) }

        #expect(await sut.storedStory(for: trip, entries: [ramen])?.isCurrent == false)
        #expect(try await sut.writeStory(for: trip, entries: [ramen]).title == "New")
    }
}
