import ClaudeForFoundationModels
import Domain
import Foundation
import FoundationModels
import os

/// One fresh session per question: an answer about one memory must not lean on another.
public final class ClaudeMemoryAnswerer: MemoryAnswerer {
    private let model: ClaudeLanguageModel
    private let logger = Logger(subsystem: "TravelJournal", category: "ask")

    public init(model: ClaudeLanguageModel) {
        self.model = model
    }

    public func answer(_ question: String, about entry: Entry, inTrip tripName: String?) async throws -> String {
        let clock = ContinuousClock()
        let start = clock.now
        do {
            let session = LanguageModelSession(model: model, instructions: AskPrompt.instructions)
            let response = try await session.respond(to: AskPrompt.prompt(question: question, entry: entry, tripName: tripName))
            logger.info("""
                ask with claude: \(Int(start.duration(to: clock.now) / .milliseconds(1))) ms, \
                input \(response.usage.input.totalTokenCount) tokens, output \(response.usage.output.totalTokenCount) tokens
                """)
            return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            logger.error("ask with claude failed: \(String(describing: error), privacy: .public)")
            throw MemoryAnswerError(error)
        }
    }
}

extension MemoryAnswerError {
    /// The same reading of cloud failures as a story's, narrowed to what an answer can run into.
    init(_ error: any Error) {
        switch TripStoryError(error) {
        case .offline: self = .offline
        case .cloudAccessDenied: self = .cloudAccessDenied
        case .declined: self = .declined
        case .notReady: self = .notReady
        case .noEntries, .tooLong, .unsupportedLanguage, .unexpected: self = .unexpected
        }
    }
}
