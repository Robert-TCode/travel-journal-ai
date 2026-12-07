import Domain
import Foundation
import Synchronization

final class StubMemoryAnswerer: MemoryAnswerer {
    private let result: Result<String, MemoryAnswerError>
    private let received = Mutex<[(question: String, entryID: UUID, tripName: String?)]>([])

    init(_ result: Result<String, MemoryAnswerError> = .success("It's black from volcanic charcoal.")) {
        self.result = result
    }

    var questions: [(question: String, entryID: UUID, tripName: String?)] { received.withLock { $0 } }

    func answer(_ question: String, about entry: Entry, inTrip tripName: String?) async throws -> String {
        received.withLock { $0.append((question, entry.id, tripName)) }
        return try result.get()
    }
}
