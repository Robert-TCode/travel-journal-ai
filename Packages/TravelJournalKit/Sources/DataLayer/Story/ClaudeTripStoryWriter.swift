import ClaudeForFoundationModels
import Domain
import Foundation
import FoundationModels
import os

/// Writes the story with Claude through Anthropic's Foundation Models bridge: the same `LanguageModelSession`,
/// schema and prompt as on device, so only the model and what it may add differ.
/// The whole journal fits Claude's context, so nothing is trimmed.
public final class ClaudeTripStoryWriter: TripStoryWriter {
    private let model: ClaudeLanguageModel
    private let logger = Logger(subsystem: "TravelJournal", category: "story")

    /// Requests go through the app's own relay (`Proxy/`), which holds the API key: the app ships only `appToken`,
    /// which opens the relay for one endpoint and one model. App Attest would remove even that, but Apple doesn't
    /// offer it to free development teams.
    public init(relay: URL, appToken: String) {
        model = ClaudeLanguageModel(
            name: .opus5_5,
            auth: .proxied(headers: ["X-App-Token": appToken]),
            // If Opus 5.5 declines a request for policy reasons, the API retries it on the recommended fallback.
            fallbacks: .serverDefault,
            baseURL: relay
        )
    }

    public var writer: TripStory.Writer { .claude }

    public func write(trip: Trip, entries: [Entry]) async throws -> TripStory.Draft {
        let clock = ContinuousClock()
        let start = clock.now
        let style = StoryPrompt.Style.withPlaceContext
        do {
            let session = LanguageModelSession(model: model, instructions: style.instructions)
            let response = try await session.respond(
                to: StoryPrompt.journal(for: trip, entries: entries),
                schema: StoryPrompt.schema(entryCount: entries.count, style: style)
            )
            let draft = try StoryPrompt.draft(from: response.content, entries: entries)
            logger.info("""
                story with claude: \(entries.count) entries, \(Int(start.duration(to: clock.now) / .milliseconds(1))) ms, \
                input \(response.usage.input.totalTokenCount) tokens, output \(response.usage.output.totalTokenCount) tokens
                """)
            return draft
        } catch {
            logger.error("story with claude failed: \(String(describing: error), privacy: .public)")
            throw TripStoryError(error)
        }
    }
}
