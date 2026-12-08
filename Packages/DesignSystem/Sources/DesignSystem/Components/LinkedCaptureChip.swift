import SwiftUI

/// Above the dock for a minute after a photo or video is saved: the next note or voice note goes with it.
public struct LinkedCaptureChip<Thumbnail: View>: View {
    let label: String
    let onDetach: () -> Void
    let thumbnail: Thumbnail

    public init(_ label: String, onDetach: @escaping () -> Void, @ViewBuilder thumbnail: () -> Thumbnail) {
        self.label = label
        self.onDetach = onDetach
        self.thumbnail = thumbnail()
    }

    public var body: some View {
        HStack(spacing: Spacing.s) {
            thumbnail
                .frame(width: 28, height: 28)
                .clipShape(Circle())
            Text(label)
                .font(.dsMeta)
                .foregroundStyle(Palette.ink)
            Button("Keep separate", systemImage: "xmark", action: onDetach)
                .labelStyle(.iconOnly)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Palette.secondaryInk)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
                .buttonStyle(.plain)
        }
        .padding(.leading, 4)
        .padding(.vertical, 4)
        .background(Palette.fill, in: Capsule())
    }
}
