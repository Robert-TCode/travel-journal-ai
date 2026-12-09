import Domain
import Foundation
import Synchronization

struct MockIndexerError: Error {}

final class MockEntryIndexer: EntryIndexer {
    private let result: Result<EntryIndex, any Error>
    private let partials: [EntryIndex]
    private let state = Mutex<(order: [String], inFlight: Int, maxInFlight: Int)>(([], 0, 0))
    private let received = Mutex<[Entry]>([])

    init(returning result: Result<EntryIndex, any Error>, partials: [EntryIndex] = []) {
        self.result = result
        self.partials = partials
    }

    var indexedTexts: [String] { state.withLock { $0.order } }
    var maxConcurrentCalls: Int { state.withLock { $0.maxInFlight } }

    var receivedEntries: [Entry] { received.withLock { $0 } }

    func index(_ entry: Entry, onPartial: @Sendable (EntryIndex) async -> Void) async throws -> EntryIndex {
        received.withLock { $0.append(entry) }
        state.withLock {
            $0.order.append(entry.text)
            $0.inFlight += 1
            $0.maxInFlight = max($0.maxInFlight, $0.inFlight)
        }
        // Give a parallel caller every chance to overlap, so a non-serial coordinator would be caught.
        for _ in 0..<5 { await Task.yield() }
        for partial in partials {
            await onPartial(partial)
        }
        state.withLock { $0.inFlight -= 1 }
        return try result.get()
    }
}

final class SpyEntryRepository: EntryRepository {
    private let stored = Mutex<[Entry]>([])

    var entries: [Entry] { stored.withLock { $0 } }

    func save(_ entry: Entry) async throws {
        stored.withLock { entries in
            entries.removeAll { $0.id == entry.id }
            entries.append(entry)
        }
    }

    /// The trip's stored entries once, like a store's first delivery.
    func entryUpdates(tripID: UUID) -> AsyncStream<[Entry]> {
        let snapshot = entries.filter { $0.tripID == tripID }
        return AsyncStream {
            $0.yield(snapshot)
            $0.finish()
        }
    }

    /// The stored entries once, newest first, like a store's first delivery.
    func allEntryUpdates() -> AsyncStream<[Entry]> {
        let snapshot = entries.sorted { $0.createdAt > $1.createdAt }
        return AsyncStream {
            $0.yield(snapshot)
            $0.finish()
        }
    }

    /// Stores the entry and hands it back, as Capture does before it enqueues: indexing only updates stored entries.
    func saved(_ entry: Entry) async -> Entry {
        try? await save(entry)
        return entry
    }

    func entry(withID id: UUID) -> Entry? {
        entries.first { $0.id == id }
    }

    func update(entryID: UUID, _ change: @Sendable (inout Entry) -> Void) -> Entry? {
        stored.withLock { entries in
            guard let index = entries.firstIndex(where: { $0.id == entryID }) else { return nil }
            change(&entries[index])
            return entries[index]
        }
    }

    func delete(entryID: UUID) async throws {
        stored.withLock { $0.removeAll { $0.id == entryID } }
    }

    func pendingEntries() -> [Entry] {
        entries.filter { $0.indexingStatus == .pending }.sorted { $0.createdAt < $1.createdAt }
    }
}

final class StubContextProvider: EntryContextProvider {
    private let context: EntryContext
    private let calls = Mutex(0)

    init(context: EntryContext = .empty) {
        self.context = context
    }

    var callCount: Int { calls.withLock { $0 } }

    func currentContext() async -> EntryContext {
        calls.withLock { $0 += 1 }
        return context
    }
}

struct StubTranscriber: Transcriber {
    var result: Result<String, any Error> = .success("")
    var videoResult: Result<String, any Error> = .success("")

    func transcribe(audioNamed name: String) async throws -> String {
        try result.get()
    }

    func transcribe(videoNamed name: String) async throws -> String {
        try videoResult.get()
    }
}

final class SpySearchIndex: EntrySearchIndex {
    private let calls = Mutex<[[SearchableEntry]]>([])
    private let error: (any Error)?

    init(failingWith error: (any Error)? = nil) {
        self.error = error
    }

    var batches: [[SearchableEntry]] { calls.withLock { $0 } }

    func index(_ entries: [SearchableEntry]) async throws {
        calls.withLock { $0.append(entries) }
        if let error { throw error }
    }

    private let removals = Mutex<[UUID]>([])
    var removedIDs: [UUID] { removals.withLock { $0 } }

    func remove(entryIDs: [UUID]) async throws {
        removals.withLock { $0.append(contentsOf: entryIDs) }
        if let error { throw error }
    }
}
