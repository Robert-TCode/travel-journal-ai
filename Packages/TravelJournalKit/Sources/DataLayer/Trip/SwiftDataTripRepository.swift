import Domain
import Foundation
import SwiftData

@ModelActor
public actor SwiftDataTripRepository: TripRepository {
    private var observers: [UUID: AsyncStream<[Trip]>.Continuation] = [:]

    public func save(_ trip: Trip) throws {
        let id = trip.id
        var descriptor = FetchDescriptor<TripRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        if let record = try modelContext.fetch(descriptor).first {
            record.update(from: trip)
        } else {
            modelContext.insert(TripRecord(trip))
        }
        try modelContext.save()

        let snapshot = (try? allTrips()) ?? []
        for continuation in observers.values {
            continuation.yield(snapshot)
        }
    }

    public func tripUpdates() -> AsyncStream<[Trip]> {
        let (stream, continuation) = AsyncStream.makeStream(of: [Trip].self, bufferingPolicy: .bufferingNewest(1))
        let observerID = UUID()
        observers[observerID] = continuation
        continuation.yield((try? allTrips()) ?? [])
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(observerID) }
        }
        return stream
    }

    public func ongoingTrip() throws -> Trip? {
        var descriptor = FetchDescriptor<TripRecord>(predicate: #Predicate { $0.endedAt == nil })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first?.trip
    }

    public func trip(withID id: UUID) throws -> Trip? {
        var descriptor = FetchDescriptor<TripRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first?.trip
    }

    public func delete(tripID: UUID) throws {
        var descriptor = FetchDescriptor<TripRecord>(predicate: #Predicate { $0.id == tripID })
        descriptor.fetchLimit = 1
        guard let record = try modelContext.fetch(descriptor).first else { return }
        modelContext.delete(record)
        try modelContext.save()

        let snapshot = (try? allTrips()) ?? []
        for continuation in observers.values {
            continuation.yield(snapshot)
        }
    }

    private func allTrips() throws -> [Trip] {
        try modelContext.fetch(FetchDescriptor<TripRecord>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])).map(\.trip)
    }

    private func removeObserver(_ id: UUID) {
        observers[id] = nil
    }
}
