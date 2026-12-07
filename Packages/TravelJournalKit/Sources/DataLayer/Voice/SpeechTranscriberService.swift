import AVFoundation
import Domain
import Speech
import os

/// On-device transcription with SpeechAnalyzer. Content is English, so the locale is fixed.
public struct SpeechTranscriberService: Transcriber {
    private let media: any MediaStore
    private let locale = Locale(identifier: "en-US")

    public init(media: any MediaStore) {
        self.media = media
    }

    /// `SpeechTranscriber` is the newer, better model but isn't supported on every device (nor the simulator);
    /// `DictationTranscriber` covers the rest.
    public func transcribe(audioNamed name: String) async throws -> String {
        let file = try AVAudioFile(forReading: media.audioURL(named: name))
        return try await transcribe { format in try Self.pcmInput(from: file, in: format) }
    }

    /// The video's sound is read straight into the analyzer's format, so no audio file is extracted to disk.
    public func transcribe(videoNamed name: String) async throws -> String {
        let clock = ContinuousClock()
        let start = clock.now
        let asset = AVURLAsset(url: media.videoURL(named: name))
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            Self.logger.info("video transcript: no sound track")
            return ""
        }
        let transcript = try await transcribe { format in try Self.pcmInput(from: asset, track: track, in: format) }
        let milliseconds = Int(start.duration(to: clock.now) / .milliseconds(1))
        Self.logger.info("video transcript: \(milliseconds) ms, \(transcript.split(separator: " ").count) words")
        return transcript
    }

    private func transcribe(input: (AVAudioFormat) throws -> AsyncStream<AnalyzerInput>) async throws -> String {
        if SpeechTranscriber.isAvailable {
            let module = SpeechTranscriber(locale: locale, preset: .transcription)
            return try await transcribe(input, with: module, results: module.results.map { String($0.text.characters) })
        } else {
            let module = DictationTranscriber(locale: locale, preset: .longDictation)
            return try await transcribe(input, with: module, results: module.results.map { String($0.text.characters) })
        }
    }

    private func transcribe(
        _ makeInput: (AVAudioFormat) throws -> AsyncStream<AnalyzerInput>,
        with module: some SpeechModule,
        results: some AsyncSequence<String, any Error> & Sendable
    ) async throws -> String {
        // The language model is a separate download; the first voice note triggers it.
        do {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
                try await request.downloadAndInstall()
            }
        } catch {
            // Usually no network yet: the note stays pending and is transcribed on a later launch.
            throw IndexingError.temporarilyUnavailable
        }
        // The analyzer only accepts specific PCM formats, not the AAC we record in.
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
            throw TranscriptionError.noCompatibleAudioFormat
        }
        let input = try makeInput(format)

        // Start collecting before analysis begins, so no result is missed.
        async let text = results.reduce(into: "") { $0 += $1 }
        let analyzer = SpeechAnalyzer(modules: [module])
        if let end = try await analyzer.analyzeSequence(input) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Reads the whole note and converts it in one pass; voice notes are short, so this stays small.
    private static func pcmInput(from file: AVAudioFile, in format: AVAudioFormat) throws -> AsyncStream<AnalyzerInput> {
        guard let converter = AVAudioConverter(from: file.processingFormat, to: format),
              let source = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
        else { throw TranscriptionError.noCompatibleAudioFormat }
        try file.read(into: source)

        let ratio = format.sampleRate / file.processingFormat.sampleRate
        let capacity = AVAudioFrameCount(Double(source.frameLength) * ratio) + 1024
        guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
            throw TranscriptionError.noCompatibleAudioFormat
        }
        var consumed = false
        var conversionError: NSError?
        converter.convert(to: converted, error: &conversionError) { _, status in
            if consumed {
                status.pointee = .endOfStream
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return source
        }
        if let conversionError { throw conversionError }

        return AsyncStream { continuation in
            continuation.yield(AnalyzerInput(buffer: converted))
            continuation.finish()
        }
    }
}

extension SpeechTranscriberService {
    static let logger = Logger(subsystem: "TravelJournal", category: "voice")

    /// Longer clips are rare in a journal; the cap keeps a long recording from holding the analyzer for minutes.
    static let videoSoundLimit = CMTime(seconds: 300, preferredTimescale: 600)

    /// Decodes the sound track as PCM in the analyzer's format and hands it over buffer by buffer.
    static func pcmInput(from asset: AVAsset, track: AVAssetTrack, in format: AVAudioFormat) throws -> AsyncStream<AnalyzerInput> {
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: .zero, duration: videoSoundLimit)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: format.streamDescription.pointee.mBitsPerChannel,
            AVLinearPCMIsFloatKey: format.commonFormat == .pcmFormatFloat32 || format.commonFormat == .pcmFormatFloat64,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: !format.isInterleaved,
        ])
        guard reader.canAdd(output) else { throw TranscriptionError.noCompatibleAudioFormat }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? TranscriptionError.noCompatibleAudioFormat }

        var buffers: [AVAudioPCMBuffer] = []
        while let sample = output.copyNextSampleBuffer() {
            let frames = AVAudioFrameCount(CMSampleBufferGetNumSamples(sample))
            guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { continue }
            buffer.frameLength = frames
            let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
                sample, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList
            )
            if status == noErr {
                buffers.append(buffer)
            }
        }
        if reader.status == .failed {
            throw reader.error ?? TranscriptionError.noCompatibleAudioFormat
        }
        return AsyncStream { continuation in
            for buffer in buffers {
                continuation.yield(AnalyzerInput(buffer: buffer))
            }
            continuation.finish()
        }
    }
}

enum TranscriptionError: Error {
    case noCompatibleAudioFormat
}
