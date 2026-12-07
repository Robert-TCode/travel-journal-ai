import Foundation

/// Answers a question about one memory with what is known about its place or subject: the black ice cream at
/// Owakudani, the dish in a photo. World knowledge the on-device model doesn't have, so only a cloud model does this,
/// and only when the user asks.
public protocol MemoryAnswerer: Sendable {
    func answer(_ question: String, about entry: Entry, inTrip tripName: String?) async throws -> String
}

/// Why there's no answer, in terms the screen can explain.
public enum MemoryAnswerError: Error, Equatable {
    case offline
    /// The relay refused the app; retrying won't help.
    case cloudAccessDenied
    case declined
    /// Busy or rate limited: trying again later can work.
    case notReady
    case unexpected
}
