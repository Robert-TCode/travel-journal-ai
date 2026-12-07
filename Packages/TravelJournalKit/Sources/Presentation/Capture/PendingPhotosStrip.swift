import DesignSystem
import SwiftUI
import UIKit

/// The media picked for the entry being written, each with a remove button.
struct PendingPhotosStrip: View {
    let photos: [PendingPhoto]
    let video: PendingVideo?
    var hasVoiceNote = false
    let onRemove: (PendingPhoto) -> Void
    let onRemoveVideo: () -> Void
    var onRemoveVoiceNote: () -> Void = {}

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.s) {
                if let video {
                    thumbnail(video.thumbnail)
                        .overlay {
                            Image(systemName: "play.fill")
                                .foregroundStyle(.white)
                                .shadow(radius: 2)
                        }
                        .overlay(alignment: .topTrailing) { removeButton("Remove video", action: onRemoveVideo) }
                }
                ForEach(photos) { photo in
                    thumbnail(photo.thumbnail)
                        .overlay(alignment: .topTrailing) { removeButton("Remove photo") { onRemove(photo) } }
                }
                if hasVoiceNote {
                    Image(systemName: "waveform")
                        .font(.dsTitle)
                        .foregroundStyle(Palette.ink)
                        .frame(width: 72, height: 72)
                        .background(Palette.fill, in: RoundedRectangle(cornerRadius: Radius.thumbnail, style: .continuous))
                        .overlay(alignment: .topTrailing) { removeButton("Remove voice note", action: onRemoveVoiceNote) }
                        .accessibilityLabel("Voice note")
                }
            }
        }
    }

    private func removeButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .black.opacity(0.55))
        }
        .buttonStyle(.plain)
        .padding(4)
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
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: Radius.thumbnail, style: .continuous))
    }
}
