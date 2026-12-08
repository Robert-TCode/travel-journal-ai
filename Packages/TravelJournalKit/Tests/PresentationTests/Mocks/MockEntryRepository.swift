import Domain
import Foundation
import Synchronization

struct MockRepositoryError: Error {}

final class MockEntryRepository: EntryRepository {
    private let shouldFail: Bool
    private let saved = Mutex<[Entry]>([])
    private let stream: AsyncStream<[Entry]>
    private let continuation: AsyncStream<[Entry]>.Continuation

    init(failing shouldFail: Bool = false) {
        self.shouldFail = shouldFail
        (stream, continuation) = AsyncStream.makeStream()
    }

    func send(_ entries: [Entry]) {
        continuation.yield(entries)
    }

    func entryUpdates(tripID: UUID) -> AsyncStream<[Entry]> {
        stream
    }

    func allEntryUpdates() -> AsyncStream<[Entry]> {
        stream
    }

    func pendingEntries() -> [Entry] { [] }

    var savedEntries: [Entry] { saved.withLock { $0 } }

    private let deleted = Mutex<[UUID]>([])
    var deletedIDs: [UUID] { deleted.withLock { $0 } }

    /// The last saved version: `savedEntries` keeps every save, in order.
    func entry(withID id: UUID) -> Entry? {
        deletedIDs.contains(id) ? nil : savedEntries.last { $0.id == id }
    }

    func update(entryID: UUID, _ change: @Sendable (inout Entry) -> Void) async throws -> Entry? {
        guard var entry = entry(withID: entryID) else { return nil }
        change(&entry)
        try await save(entry)
        return entry
    }

    func delete(entryID: UUID) async throws {
        if shouldFail { throw MockRepositoryError() }
        deleted.withLock { $0.append(entryID) }
    }

    func save(_ entry: Entry) async throws {
        if shouldFail { throw MockRepositoryError() }
        saved.withLock { $0.append(entry) }
    }
}
