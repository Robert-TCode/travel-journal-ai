import Foundation
import SwiftData
import Testing
import Domain
@testable import DataLayer

@Suite("SwiftDataEntryRepository")
struct SwiftDataEntryRepositoryTests {
    private let tripID = UUID()

    @Test(.timeLimit(.minutes(1)))
    func emitsTheCurrentListThenEveryChange() async throws {
        let sut = try JournalStore.inMemory().entries
        var updates = await sut.entryUpdates(tripID: tripID).makeAsyncIterator()
        #expect(await updates.next() == [])

        let entry = Entry(tripID: tripID, text: "Walked 20k steps.")
        try await sut.save(entry)
        #expect(await updates.next() == [entry])

        let indexed = entry.applying(EntryIndex(tags: ["walking"], mood: nil))
        try await sut.save(indexed)
        #expect(await updates.next() == [indexed])
    }

    @Test(.timeLimit(.minutes(1)))
    func listsOnlyTheTripsEntriesNewestFirst() async throws {
        let sut = try JournalStore.inMemory().entries
        try await sut.save(Entry(tripID: tripID, text: "older", createdAt: Date(timeIntervalSince1970: 100)))
        try await sut.save(Entry(tripID: tripID, text: "newer", createdAt: Date(timeIntervalSince1970: 200)))
        try await sut.save(Entry(tripID: UUID(), text: "another trip"))

        var updates = await sut.entryUpdates(tripID: tripID).makeAsyncIterator()

        #expect(await updates.next()?.map(\.text) == ["newer", "older"])
    }

    @Test func roundTripsEveryField() async throws {
        let sut = try JournalStore.inMemory().entries
        let entry = Entry(
            tripID: tripID,
            text: "Black ice cream",
            photoNames: ["a.heic", "b.jpg"],
            audioName: "note.m4a",
            transcript: "Black ice cream at Owakudani",
            videoName: "clip.mov",
            videoTranscript: "So black!",
            coordinate: Coordinate(latitude: 35.24, longitude: 139.02),
            placeName: "Hakone, Kanagawa",
            weather: .clear,
            dayPhase: .day,
            nearbyPlaces: ["Owakudani", "Hakone Ropeway"],
            landmark: "Owakudani",
            tags: ["ice cream", "happy"],
            categories: [.dessert, .view],
            indexingStatus: .done,
            savedAnswers: [
                SavedAnswer(question: "Why is it black?", text: "Volcanic charcoal.", createdAt: Date(timeIntervalSince1970: 1_000)),
                SavedAnswer(question: "Is it sweet?", text: "Mildly.", createdAt: Date(timeIntervalSince1970: 2_000)),
            ]
        )
        try await sut.save(entry)

        var updates = await sut.entryUpdates(tripID: tripID).makeAsyncIterator()

        #expect(await updates.next() == [entry])
    }

    @Test func keepsWhyIndexingFailed() async throws {
        let sut = try JournalStore.inMemory().entries
        let entry = Entry(tripID: tripID, text: "Fahrt nach Hallstatt.", indexingStatus: .failed, indexingFailure: .unsupportedLanguage)
        try await sut.save(entry)

        var updates = await sut.entryUpdates(tripID: tripID).makeAsyncIterator()

        #expect(await updates.next()?.first?.indexingFailure == .unsupportedLanguage)
    }

    @Test func pendingEntriesAreOnlyPendingOnesOldestFirst() async throws {
        let sut = try JournalStore.inMemory().entries
        try await sut.save(Entry(tripID: tripID, text: "newer", createdAt: Date(timeIntervalSince1970: 200)))
        try await sut.save(Entry(tripID: tripID, text: "older", createdAt: Date(timeIntervalSince1970: 100)))
        try await sut.save(Entry(tripID: tripID, text: "done", indexingStatus: .done))
        try await sut.save(Entry(tripID: tripID, text: "failed", indexingStatus: .failed))

        #expect(try await sut.pendingEntries().map(\.text) == ["older", "newer"])
    }

    /// What survives a relaunch: a second repository over the same store sees the first one's writes.
    @Test func anotherRepositoryOnTheSameStoreSeesSavedEntries() async throws {
        let container = try ModelContainer(for: EntryRecord.self, TripRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let entry = Entry(tripID: tripID, text: "Saved before relaunch")
        try await SwiftDataEntryRepository(modelContainer: container).save(entry)

        var updates = await SwiftDataEntryRepository(modelContainer: container).entryUpdates(tripID: tripID).makeAsyncIterator()

        #expect(await updates.next() == [entry])
    }

    @Test(.timeLimit(.minutes(1)))
    func allEntriesSpanEveryTrip() async throws {
        let sut = try JournalStore.inMemory().entries
        var updates = await sut.allEntryUpdates().makeAsyncIterator()
        #expect(await updates.next() == [])

        try await sut.save(Entry(tripID: tripID, text: "Japan"))
        _ = await updates.next()
        try await sut.save(Entry(tripID: UUID(), text: "Norway"))

        #expect(await updates.next()?.count == 2)
    }

    @Test func updateNeverInsertsAMissingEntry() async throws {
        let sut = try JournalStore.inMemory().entries

        let updated = try await sut.update(entryID: UUID()) { $0.text = "deleted meanwhile" }

        #expect(updated == nil)
        var updates = await sut.entryUpdates(tripID: tripID).makeAsyncIterator()
        #expect(await updates.next() == [])
    }

    /// Only what the closure changes is written: a field another writer stored meanwhile stays.
    @Test func updateChangesTheStoredEntryInPlace() async throws {
        let sut = try JournalStore.inMemory().entries
        let entry = Entry(tripID: tripID, text: "", photoNames: ["onsen.jpg"])
        try await sut.save(entry)
        try await sut.update(entryID: entry.id) { $0.placeName = "Hakone" }

        let updated = try await sut.update(entryID: entry.id) { $0.text = "So quiet up here" }

        #expect(updated?.placeName == "Hakone")
        #expect(try await sut.entry(withID: entry.id) == updated)
    }

    @Test(.timeLimit(.minutes(1)))
    func deletingAnEntryTellsObservers() async throws {
        let sut = try JournalStore.inMemory().entries
        let kept = Entry(tripID: tripID, text: "kept", createdAt: Date(timeIntervalSince1970: 100))
        let removed = Entry(tripID: tripID, text: "removed", createdAt: Date(timeIntervalSince1970: 200))
        try await sut.save(kept)
        try await sut.save(removed)
        var updates = await sut.entryUpdates(tripID: tripID).makeAsyncIterator()
        #expect(await updates.next()?.count == 2)

        try await sut.delete(entryID: removed.id)

        #expect(await updates.next() == [kept])
    }
}
