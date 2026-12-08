import Domain
import Foundation
import Observation

/// One recording at a time, shared by every screen that records: what happens to the finished file is the screen's call.
@MainActor @Observable
final class VoiceRecording {
    private let recorder: any VoiceRecorder

    private(set) var startedAt: Date?
    private(set) var microphoneDenied = false
    private(set) var failed = false
    private(set) var tooShort = false

    init(recorder: any VoiceRecorder) {
        self.recorder = recorder
    }

    var isRecording: Bool { startedAt != nil }

    func start() async {
        microphoneDenied = false
        failed = false
        tooShort = false
        // Shown as recording from the press: waiting for the audio session made the button feel slow to respond.
        startedAt = .now
        do {
            try await recorder.start()
        } catch VoiceRecorderError.microphoneAccessDenied {
            startedAt = nil
            microphoneDenied = true
        } catch is CancellationError {
            // Cancelled before recording began; nothing went wrong.
            startedAt = nil
        } catch {
            startedAt = nil
            failed = true
        }
    }

    func cancel() async {
        startedAt = nil
        await recorder.cancel()
    }

    /// The recording's temporary file, or nil when it was too short to keep.
    func finish() async -> URL? {
        startedAt = nil
        guard let recording = await recorder.stop() else {
            tooShort = true
            return nil
        }
        return recording
    }
}
