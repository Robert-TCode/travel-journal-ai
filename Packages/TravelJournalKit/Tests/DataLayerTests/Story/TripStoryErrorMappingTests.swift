import ClaudeForFoundationModels
import Domain
import Foundation
import FoundationModels
import Testing
@testable import DataLayer

/// Stories are retried by the user, so only failures that can really pass are reported as "not ready".
@Suite("Model errors to story errors")
struct TripStoryErrorMappingTests {
    @Test func aJournalTooLongForTheContextIsTooLong() {
        let error = LanguageModelError.contextSizeExceeded(.init(contextSize: 8192, tokenCount: 9000, debugDescription: ""))

        #expect(TripStoryError(error) == .tooLong)
    }

    @Test func busyOrDownloadingIsNotReady() {
        #expect(TripStoryError(LanguageModelError.rateLimited(.init(resetDate: nil, debugDescription: ""))) == .notReady)
        #expect(TripStoryError(SystemLanguageModel.Error.assetsUnavailable(.init(debugDescription: ""))) == .notReady)
        #expect(TripStoryError(LanguageModelSession.Error.concurrentRequests) == .notReady)
    }

    @Test func guardrailsAreDeclined() {
        #expect(TripStoryError(LanguageModelError.guardrailViolation(.init(debugDescription: ""))) == .declined)
    }

    /// Unlike indexing, which retries untyped runtime errors silently on the next launch.
    @Test func anUntypedRuntimeErrorIsUnexpected() {
        #expect(TripStoryError(NSError(domain: "FoundationModels.LanguageModelError", code: -1)) == .unexpected)
    }

    @Test func aStoryErrorPassesThrough() {
        #expect(TripStoryError(TripStoryError.tooLong) == .tooLong)
    }

    /// Retrying the same tap can't fix a missing or rejected App Attest credential, so it isn't "not ready".
    @Test(arguments: [ClaudeError.missingCredential, .attestationUnsupported, .attestationFailed])
    func aClaudeCredentialProblemIsAccessDenied(error: ClaudeError) {
        #expect(TripStoryError(error) == .cloudAccessDenied)
    }

    @Test func noConnectionIsOffline() {
        #expect(TripStoryError(URLError(.notConnectedToInternet)) == .offline)
    }

    /// Private Cloud Compute: no network is offline; a spent daily quota or a busy service passes with time.
    @Test func privateCloudComputeFailuresSayWhetherLaterHelps() {
        #expect(TripStoryError(PrivateCloudComputeLanguageModel.Error.networkFailure(.init(debugDescription: ""))) == .offline)
        #expect(TripStoryError(PrivateCloudComputeLanguageModel.Error.quotaLimitReached(.init(debugDescription: ""))) == .notReady)
    }
}
