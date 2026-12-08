import AVFoundation
import UIKit

/// A still from a video for thumbnails and tiles, decoded at the size it is shown.
enum VideoFrames {
    static func thumbnail(of url: URL, side: CGFloat) async -> UIImage? {
        await ThumbnailCache.shared.image(for: url, side: side) {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: side, height: side)
            // A moment in, rather than the first frame, which is often black or blurred.
            guard let (image, _) = try? await generator.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)) else { return nil }
            return UIImage(cgImage: image)
        }
    }
}
