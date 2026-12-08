import AVFoundation
import Domain
import OSLog

/// AAC in an .m4a file: small enough to keep every voice note, and readable by the transcriber.
@MainActor
public final class AudioFileVoiceRecorder: VoiceRecorder {
    private let logger = Logger(subsystem: "TravelJournal", category: "voice")
    private var recorder: AVAudioRecorder?
    /// Starting waits for permission and the audio session; the sheet can be cancelled or swiped away meanwhile.
    private var isStarting = false
    private var cancelledWhileStarting = false

    public nonisolated init() {}

    public func start() async throws {
        let clock = ContinuousClock()
        let begin = clock.now
        isStarting = true
        cancelledWhileStarting = false
        defer { isStarting = false }
        // Asking again when already granted still costs a round trip before every recording.
        if AVAudioApplication.shared.recordPermission != .granted {
            guard await AVAudioApplication.requestRecordPermission() else {
                throw VoiceRecorderError.microphoneAccessDenied
            }
        }
        do {
            try await Self.activateSession()
        } catch {
            logger.error("Audio session failed to start: \(error, privacy: .public)")
            throw error
        }
        // Without this, a recording cancelled mid-start would begin after its sheet is gone, with the mic left on.
        guard !cancelledWhileStarting, !Task.isCancelled else {
            await Self.deactivateSession()
            throw CancellationError()
        }

        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        guard recorder.record() else {
            logger.error("AVAudioRecorder refused to record")
            await Self.deactivateSession()
            throw VoiceRecorderError.couldNotStart
        }
        self.recorder = recorder
        logger.info("recording started in \(Int(begin.duration(to: clock.now) / .milliseconds(1))) ms")
    }

    public func stop() async -> URL? {
        guard let recorder else { return nil }
        let duration = recorder.currentTime
        recorder.stop()
        self.recorder = nil
        await Self.deactivateSession()
        // Under a second is a slip of the thumb on the hold-to-talk button, not a note.
        guard duration >= 1 else {
            recorder.deleteRecording()
            return nil
        }
        return recorder.url
    }

    public func cancel() async {
        guard let recorder else {
            if isStarting { cancelledWhileStarting = true }
            return
        }
        recorder.stop()
        recorder.deleteRecording()
        self.recorder = nil
        await Self.deactivateSession()
    }

    private static func activateSession() async throws {
        let session = AVAudioSession.sharedInstance()
        // A real iPhone rejects .spokenAudio (a playback mode) with .record, error -50; the simulator accepts it.
        if session.category != .record || session.mode != .default {
            try session.setCategory(.record, mode: .default)
        }
        // The synchronous setActive blocks the main thread long enough that the recording sheet seemed not to open.
        guard try await session.activate(options: []) else { throw VoiceRecorderError.couldNotStart }
    }

    /// Lets music or a podcast that was paused for the recording resume.
    private static func deactivateSession() async {
        _ = try? await AVAudioSession.sharedInstance().deactivate(options: .notifyOthersOnDeactivation)
    }
}
