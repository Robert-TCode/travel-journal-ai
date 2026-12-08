import DesignSystem
import SwiftUI
import UIKit

/// A photo that fills whatever frame it gets, decoded at that size rather than full resolution.
struct PhotoFill: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Palette.fill
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                }
            }
            .task(id: url) {
                let side = max(proxy.size.width, proxy.size.height) * 3
                image = await PhotoThumbnail.thumbnail(of: url, side: side)
            }
        }
    }
}

/// A still from a video, filling its frame like a photo.
struct VideoStillFill: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Palette.fill
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                }
            }
            .task(id: url) {
                image = await VideoFrames.thumbnail(of: url, side: max(proxy.size.width, proxy.size.height) * 3)
            }
        }
    }
}
