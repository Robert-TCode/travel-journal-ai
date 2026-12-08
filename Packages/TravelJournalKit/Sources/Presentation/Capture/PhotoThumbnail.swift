import DesignSystem
import SwiftUI
import UIKit

/// Decodes a small thumbnail off the main thread instead of the full-resolution photo.
struct PhotoThumbnail: View {
    static let defaultSize: CGFloat = 56

    let url: URL
    var size: CGFloat = defaultSize

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Palette.fill
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Radius.thumbnail, style: .continuous))
        .task(id: url) {
            image = await Self.thumbnail(of: url, side: size * 3)
        }
    }

    /// `path(percentEncoded: false)`: photos live under "Application Support", and the encoded
    /// "Application%20Support" is not a file `UIImage` can open.
    static func thumbnail(of url: URL, side: CGFloat) async -> UIImage? {
        await ThumbnailCache.shared.image(for: url, side: side) {
            await UIImage(contentsOfFile: url.path(percentEncoded: false))?.byPreparingThumbnail(ofSize: CGSize(width: side, height: side))
        }
    }
}

/// A timeline scrolls past the same photos again and again; decoding each once keeps scrolling smooth.
/// NSCache drops entries on its own under memory pressure.
actor ThumbnailCache {
    static let shared = ThumbnailCache()

    private let images = NSCache<NSString, UIImage>()

    func image(for url: URL, side: CGFloat, make: @Sendable () async -> UIImage?) async -> UIImage? {
        let key = "\(url.path())#\(Int(side))" as NSString
        if let cached = images.object(forKey: key) { return cached }
        guard let image = await make() else { return nil }
        images.setObject(image, forKey: key)
        return image
    }
}
