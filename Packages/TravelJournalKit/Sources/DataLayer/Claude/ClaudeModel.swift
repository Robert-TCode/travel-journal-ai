import ClaudeForFoundationModels
import Foundation

/// The one Claude model the app uses, reached through the app's own relay (`Proxy/`), which holds the API key:
/// the app ships only `appToken`, which opens the relay for one endpoint and one model. App Attest would remove even
/// that, but Apple doesn't offer it to free development teams.
public enum ClaudeModel {
    public static func make(relay: URL, appToken: String) -> ClaudeLanguageModel {
        ClaudeLanguageModel(
            name: .opus5_5,
            auth: .proxied(headers: ["X-App-Token": appToken]),
            // If Opus 5.5 declines a request for policy reasons, the API retries it on the recommended fallback.
            fallbacks: .serverDefault,
            baseURL: relay
        )
    }
}

/// Everything that can run on Claude, sharing one model, so the app target never imports the Claude package.
public struct ClaudeServices: Sendable {
    public let storyWriter: ClaudeTripStoryWriter
    public let answerer: ClaudeMemoryAnswerer
    public let searcher: FoundationModelsMemorySearcher

    public init(relay: URL, appToken: String) {
        let model = ClaudeModel.make(relay: relay, appToken: appToken)
        storyWriter = ClaudeTripStoryWriter(model: model)
        answerer = ClaudeMemoryAnswerer(model: model)
        searcher = .claude(model)
    }
}
