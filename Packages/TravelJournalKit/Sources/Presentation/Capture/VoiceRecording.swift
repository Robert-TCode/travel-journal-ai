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
        do {
            try await recorder.start()
            startedAt = .now
        } catch VoiceRecorderError.microphoneAccessDenied {
            microphoneDenied = true
        } catch is CancellationError {
            // The user closed the sheet before recording began; nothing went wrong.
        } catch {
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
