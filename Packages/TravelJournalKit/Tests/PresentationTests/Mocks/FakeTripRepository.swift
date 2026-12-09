import Domain
import Foundation
import Synchronization

/// Behaves like a real store: keeps trips newest first and notifies every observer on save.
/// `ongoingTrip()` yields a few times so concurrent callers can interleave, as with a real store.
final class FakeTripRepository: TripRepository {
    struct SaveFailed: Error {}

    private let state: Mutex<(trips: [Trip], observers: [AsyncStream<[Trip]>.Continuation])>
    private let failing: Bool

    init(trips: [Trip] = [], failing: Bool = false) {
        state = Mutex((trips, []))
        self.failing = failing
    }

    var trips: [Trip] { state.withLock { $0.trips } }

    func save(_ trip: Trip) async throws {
        if failing { throw SaveFailed() }
        state.withLock { state in
            if let index = state.trips.firstIndex(where: { $0.id == trip.id }) {
                state.trips[index] = trip
            } else {
                state.trips.insert(trip, at: 0)
            }
            for observer in state.observers { observer.yield(state.trips) }
        }
    }

    func tripUpdates() -> AsyncStream<[Trip]> {
        let (stream, continuation) = AsyncStream.makeStream(of: [Trip].self)
        state.withLock { state in
            state.observers.append(continuation)
            continuation.yield(state.trips)
        }
        return stream
    }

    func ongoingTrip() async -> Trip? {
        for _ in 0..<5 { await Task.yield() }
        return trips.first(where: \.isOngoing)
    }

    func trip(withID id: UUID) -> Trip? {
        trips.first { $0.id == id }
    }

    func delete(tripID: UUID) async throws {
        if failing { throw SaveFailed() }
        state.withLock { state in
            state.trips.removeAll { $0.id == tripID }
            for observer in state.observers { observer.yield(state.trips) }
        }
    }
}
