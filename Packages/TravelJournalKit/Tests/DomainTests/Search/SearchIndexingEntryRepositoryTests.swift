import Foundation
import Testing
import Domain

@Suite("Search indexing on save")
struct SearchIndexingEntryRepositoryTests {
    private let japan = Trip(name: "Japan")
    private let store = SpyEntryRepository()

    @Test func indexesEverySavedEntryWithItsTripName() async throws {
        let index = SpySearchIndex()
        let sut = SearchIndexingEntryRepository(base: store, trips: FakeTripRepository(trips: [japan]), searchIndex: index)
        let entry = Entry(tripID: japan.id, text: "Black ice cream")

        try await sut.save(entry)

        #expect(store.entries == [entry])
        #expect(index.batches == [[SearchableEntry(entry: entry, tripName: "Japan")]])
    }

    /// Search is a convenience; the memory itself must never be lost to it.
    @Test func aFailingSearchIndexDoesNotFailTheSave() async throws {
        let sut = SearchIndexingEntryRepository(
            base: store,
            trips: FakeTripRepository(trips: [japan]),
            searchIndex: SpySearchIndex(failingWith: MockIndexerError())
        )
        let entry = Entry(tripID: japan.id, text: "Ferry to Miyajima")

        try await sut.save(entry)

        #expect(store.entries == [entry])
    }

    @Test(.timeLimit(.minutes(1)))
    func reindexesEveryStoredEntryInOneBatch() async throws {
        let norway = Trip(name: "Norway")
        let ramen = Entry(tripID: japan.id, text: "Ramen", createdAt: Date(timeIntervalSince1970: 200))
        let fjord = Entry(tripID: norway.id, text: "Fjord view", createdAt: Date(timeIntervalSince1970: 100))
        try await store.save(ramen)
        try await store.save(fjord)
        let index = SpySearchIndex()
        let sut = SearchIndexingEntryRepository(base: store, trips: FakeTripRepository(trips: [japan, norway]), searchIndex: index)

        await sut.reindexAll()

        #expect(index.batches == [[
            SearchableEntry(entry: ramen, tripName: "Japan"),
            SearchableEntry(entry: fjord, tripName: "Norway"),
        ]])
    }

    @Test func aDeletedEntryLeavesSearchToo() async throws {
        let index = SpySearchIndex()
        let sut = SearchIndexingEntryRepository(base: store, trips: FakeTripRepository(trips: [japan]), searchIndex: index)
        let entry = Entry(tripID: japan.id, text: "Black ice cream")
        try await store.save(entry)

        try await sut.delete(entryID: entry.id)

        #expect(store.entries.isEmpty)
        #expect(index.removedIDs == [entry.id])
    }

    /// Indexing finishing after a delete must not put the memory back in search results.
    @Test func updatingADeletedEntryIndexesNothing() async throws {
        let index = SpySearchIndex()
        let sut = SearchIndexingEntryRepository(base: store, trips: FakeTripRepository(trips: [japan]), searchIndex: index)

        let updated = try await sut.update(entryID: UUID()) { $0.text = "Gone" }

        #expect(updated == nil)
        #expect(store.entries.isEmpty)
        #expect(index.batches.isEmpty)
    }
}
