import Domain
import Foundation
import FoundationModels
import os
import Synchronization

/// Writes the recap with Apple's Private Cloud Compute model, retell-only like on device until the eval says otherwise.
/// Needs the PCC entitlement; without it `isAvailable` is false.
public final class PrivateCloudComputeTripStoryWriter: TripStoryWriter {
    private let model: PrivateCloudComputeLanguageModel
    private let logger = Logger(subsystem: "TravelJournal", category: "story")
    private let availability = Mutex(false)

    public init() {
        model = PrivateCloudComputeLanguageModel()
    }

    /// False until `refreshAvailability()` has asked.
    public var isAvailable: Bool { availability.withLock { $0 } }

    /// Asking PCC may wait on a system service, and the recap's label reads which model will write it on every render.
    /// So it is asked once, off the main thread.
    @concurrent
    public func refreshAvailability() async {
        let clock = ContinuousClock()
        let start = clock.now
        let available = model.isAvailable
        availability.withLock { $0 = available }
        logger.info("pcc available: \(available, privacy: .public), asked in \(Int(start.duration(to: clock.now) / .milliseconds(1))) ms")
    }

    public var writer: TripStory.Writer { .privateCloudCompute }

    public func write(trip: Trip, entries: [Entry]) async throws -> TripStory.Draft {
        let clock = ContinuousClock()
        let start = clock.now
        let style = StoryPrompt.Style.retellOnly
        let schema = try StoryPrompt.schema(entryCount: entries.count, dayNumbers: StoryPrompt.dayNumbers(for: trip, entries: entries), momentCount: StoryPrompt.momentGroups(in: entries).count, style: style)
        // PCC can't count tokens up front, so a journal over its context is retried with shorter notes.
        for noteLength in StoryPrompt.noteLengths {
            do {
                let session = LanguageModelSession(model: model, instructions: style.instructions)
                let response = try await session.respond(to: StoryPrompt.journal(for: trip, entries: entries, noteLength: noteLength), schema: schema)
                let draft = try StoryPrompt.draft(from: response.content, entries: entries)
                logger.info("""
                    recap with pcc: \(entries.count) entries\(noteLength.map { ", notes trimmed to \($0) characters" } ?? "", privacy: .public), \
                    \(Int(start.duration(to: clock.now) / .milliseconds(1))) ms, \
                    input \(response.usage.input.totalTokenCount) tokens, output \(response.usage.output.totalTokenCount) tokens
                    """)
                return draft
            } catch LanguageModelError.contextSizeExceeded {
                continue
            } catch {
                logger.error("recap with pcc failed: \(String(describing: error), privacy: .public)")
                throw TripStoryError(error)
            }
        }
        throw TripStoryError.tooLong
    }
}
