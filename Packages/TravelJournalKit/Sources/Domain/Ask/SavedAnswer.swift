import Foundation

/// A cloud model's answer the user chose to keep on a memory. Stored apart from the memory's own words and always
/// shown as AI-written, so the journal never reads as if the user wrote it. Not indexed for search: search finds
/// what the user recorded, not what a model said about it.
public struct SavedAnswer: Sendable, Equatable {
    public let question: String
    public let text: String
    public let createdAt: Date

    public init(question: String, text: String, createdAt: Date = .now) {
        self.question = question
        self.text = text
        self.createdAt = createdAt
    }
}
