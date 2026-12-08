import DesignSystem
import SwiftUI
import UIKit

/// What the draft holds besides its words. ✕ splits a capture off into a memory of its own; nothing taken is thrown away.
struct DraftAttachments: View {
    let photos: [PendingPhoto]
    let video: PendingVideo?
    let hasVoiceNote: Bool
    let onSplitOff: (PendingPhoto) -> Void
    let onSplitOffVideo: () -> Void
    let onSplitOffVoiceNote: () -> Void

    private static let side: CGFloat = 48

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.s) {
                if let video {
                    thumbnail(video.thumbnail)
                        .overlay {
                            Image(systemName: "play.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.white)
                                .shadow(radius: 2)
                        }
                        .overlay(alignment: .topTrailing) { splitButton("Save video separately", action: onSplitOffVideo) }
                }
                ForEach(photos) { photo in
                    thumbnail(photo.thumbnail)
                        .overlay(alignment: .topTrailing) { splitButton("Save photo separately") { onSplitOff(photo) } }
                }
                if hasVoiceNote {
                    Image(systemName: "waveform")
                        .font(.dsBody)
                        .foregroundStyle(Palette.ink)
                        .frame(width: Self.side, height: Self.side)
                        .background(Palette.fill, in: RoundedRectangle(cornerRadius: Radius.thumbnail, style: .continuous))
                        .overlay(alignment: .topTrailing) { splitButton("Save voice note separately", action: onSplitOffVoiceNote) }
                        .accessibilityLabel("Voice note")
                }
            }
            .padding(.top, 4)
        }
    }

    private func splitButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .black.opacity(0.55))
        }
        .buttonStyle(.plain)
        .offset(x: 4, y: -4)
        .accessibilityLabel(label)
    }

    private func thumbnail(_ image: UIImage?) -> some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Palette.fill
            }
        }
        .frame(width: Self.side, height: Self.side)
        .clipShape(RoundedRectangle(cornerRadius: Radius.thumbnail, style: .continuous))
    }
}
