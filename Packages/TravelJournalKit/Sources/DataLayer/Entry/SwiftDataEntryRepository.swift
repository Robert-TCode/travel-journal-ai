import Domain
import Foundation
import SwiftData

/// All writes go through this actor, so it notifies observers itself
/// instead of watching the store for changes made elsewhere.
@ModelActor
public actor SwiftDataEntryRepository: EntryRepository {
    /// A nil trip ID observes every trip.
    private var observers: [UUID: (tripID: UUID?, continuation: AsyncStream<[Entry]>.Continuation)] = [:]

    public func save(_ entry: Entry) throws {
        if let record = try record(withID: entry.id) {
            record.update(from: entry)
        } else {
            modelContext.insert(EntryRecord(entry))
        }
        try modelContext.save()
        notifyObservers(of: entry.tripID)
    }

    public func entry(withID id: UUID) throws -> Entry? {
        try record(withID: id)?.entry
    }

    @discardableResult
    public func update(entryID: UUID, _ change: @Sendable (inout Entry) -> Void) throws -> Entry? {
        guard let record = try record(withID: entryID) else { return nil }
        var entry = record.entry
        change(&entry)
        record.update(from: entry)
        try modelContext.save()
        notifyObservers(of: entry.tripID)
        return entry
    }

    public func delete(entryID: UUID) throws {
        guard let record = try record(withID: entryID) else { return }
        let tripID = record.tripID
        modelContext.delete(record)
        try modelContext.save()
        notifyObservers(of: tripID)
    }

    private func record(withID id: UUID) throws -> EntryRecord? {
        var descriptor = FetchDescriptor<EntryRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    private func notifyObservers(of tripID: UUID) {
        for observer in observers.values where observer.tripID == nil || observer.tripID == tripID {
            observer.continuation.yield((try? entries(in: observer.tripID)) ?? [])
        }
    }

    public func entryUpdates(tripID: UUID) -> AsyncStream<[Entry]> {
        updates(tripID: tripID)
    }

    public func allEntryUpdates() -> AsyncStream<[Entry]> {
        updates(tripID: nil)
    }

    private func updates(tripID: UUID?) -> AsyncStream<[Entry]> {
        // Only the latest list matters: a slow consumer skips intermediate snapshots instead of queueing them.
        let (stream, continuation) = AsyncStream.makeStream(of: [Entry].self, bufferingPolicy: .bufferingNewest(1))
        let observerID = UUID()
        observers[observerID] = (tripID, continuation)
        continuation.yield((try? entries(in: tripID)) ?? [])
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(observerID) }
        }
        return stream
    }

    public func pendingEntries() throws -> [Entry] {
        let pending = Entry.IndexingStatus.pending.rawValue
        let descriptor = FetchDescriptor<EntryRecord>(
            predicate: #Predicate { $0.indexingStatus == pending },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        return try modelContext.fetch(descriptor).map(\.entry)
    }

    private func entries(in tripID: UUID?) throws -> [Entry] {
        var descriptor = FetchDescriptor<EntryRecord>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        if let tripID {
            descriptor.predicate = #Predicate { $0.tripID == tripID }
        }
        return try modelContext.fetch(descriptor).map(\.entry)
    }

    private func removeObserver(_ id: UUID) {
        observers[id] = nil
    }
}
