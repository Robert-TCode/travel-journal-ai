import CoreGraphics
import Domain
import Foundation
import FoundationModels
import AVFoundation
import ImageIO
import os
import Vision

/// One fresh session per entry: a shared one would grow its transcript and leak earlier notes into later answers.
public final class FoundationModelsEntryIndexer: EntryIndexer {
    private let model: SystemLanguageModel
    private let media: any MediaStore
    private let logger = Logger(subsystem: "TravelJournal", category: "indexing")

    /// Image tokens grow with resolution; this is plenty to recognize a dish or a landscape.
    private static let maxPhotoPixelSize = 1024

    /// Off until the photo eval shows that reading text pays for its extra call; the model already sees the photo.
    private let readsTextInPhotos: Bool

    public init(model: SystemLanguageModel = .default, media: any MediaStore, readsTextInPhotos: Bool = false) {
        self.model = model
        self.media = media
        self.readsTextInPhotos = readsTextInPhotos
    }

    /// What one indexing call cost. The app only logs it; the photo eval reports it.
    public struct Measurement: Sendable {
        public let milliseconds: Int
        /// How long the user waits before the first tag starts to appear. Nil when nothing was streamed.
        public let firstPartialMilliseconds: Int?
        public let inputTokens: Int
        public let outputTokens: Int
        public let toolCalls: Int
    }

    public func index(_ entry: Entry, onPartial: @Sendable (EntryIndex) async -> Void) async throws -> EntryIndex {
        try await measuredIndex(entry, onPartial: onPartial).index
    }

    public func measuredIndex(
        _ entry: Entry,
        onPartial: @Sendable (EntryIndex) async -> Void = { _ in }
    ) async throws -> (index: EntryIndex, measurement: Measurement) {
        let text = IndexingPrompt.prompt(for: entry)
        // Only the first photo for now: each image costs tokens and latency on a small context.
        let photo = entry.photoNames.first.flatMap { Self.downsampledImage(at: media.photoURL(named: $0)) }
        // A video is seen through three stills from its start, middle and end, never as a whole.
        var frames: [CGImage] = []
        if let videoName = entry.videoName {
            frames = await Self.keyframes(of: media.videoURL(named: videoName))
        }
        // The model decides whether a photo has text worth reading; without a photo there is nothing to read.
        let tools = readsTextInPhotos && photo != nil ? Self.textReadingTools : []
        let session = LanguageModelSession(
            model: model,
            tools: tools,
            instructions: IndexingPrompt.instructions(readsTextInPhotos: !tools.isEmpty)
        )
        let clock = ContinuousClock()
        let start = clock.now

        let response: LanguageModelSession.Response<GeneratedContent>
        let index: EntryIndex
        var firstPartial: Duration?
        do {
            let schema = try IndexingSchema.schema(nearbyPlaces: entry.nearbyPlaces, asksForMood: entry.hasWrittenNote)
            let stream = session.streamResponse(schema: schema) {
                text
                if let photo {
                    Attachment(photo).label("photo")
                }
                for (number, frame) in frames.enumerated() {
                    Attachment(frame).label("video frame \(number + 1) of \(frames.count)")
                }
            }
            for try await snapshot in stream {
                guard let partial = IndexingSchema.partialIndex(from: snapshot.rawContent) else { continue }
                if firstPartial == nil {
                    firstPartial = start.duration(to: clock.now)
                }
                await onPartial(partial)
            }
            response = try await stream.collect()
            index = try IndexingSchema.index(from: response.content)
        } catch {
            logger.error("index \(entry.id, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            throw IndexingError(error)
        }

        let usage = response.usage
        let measurement = Measurement(
            milliseconds: Int(start.duration(to: clock.now) / .milliseconds(1)),
            firstPartialMilliseconds: firstPartial.map { Int($0 / .milliseconds(1)) },
            inputTokens: usage.input.totalTokenCount,
            outputTokens: usage.output.totalTokenCount,
            toolCalls: session.transcript.filter { if case .toolCalls = $0 { true } else { false } }.count
        )
        logger.info("""
            index \(entry.id, privacy: .public)\(photo == nil ? "" : " with photo", privacy: .public)\(frames.isEmpty ? "" : " with \(frames.count) video frames", privacy: .public)\(entry.spokenInVideo == nil ? "" : " and speech", privacy: .public), \
            \(entry.nearbyPlaces.count) nearby places: \(measurement.milliseconds) ms, \
            first tag after \(measurement.firstPartialMilliseconds.map { "\($0) ms" } ?? "never", privacy: .public), \
            input \(usage.input.totalTokenCount) tokens (\(usage.input.cachedTokenCount) cached), \
            output \(usage.output.totalTokenCount) tokens, \(measurement.toolCalls) tool calls
            """)

        return (index, measurement)
    }

    /// `OCRTool` doesn't exist in the simulator SDK, so there the option silently does nothing.
    private static var textReadingTools: [any Tool] {
        #if targetEnvironment(simulator)
        []
        #else
        [OCRTool()]
        #endif
    }

    /// Three moments spread over the clip, small enough that three cost about what one photo does.
    static func keyframes(of url: URL, count: Int = 3) async -> [CGImage] {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration), duration.seconds > 0 else { return [] }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 640)
        var frames: [CGImage] = []
        for step in 0..<count {
            let fraction = (Double(step) + 0.5) / Double(count)
            if let (image, _) = try? await generator.image(at: CMTime(seconds: duration.seconds * fraction, preferredTimescale: 600)) {
                frames.append(image)
            }
        }
        return frames
    }

    private static func downsampledImage(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPhotoPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
