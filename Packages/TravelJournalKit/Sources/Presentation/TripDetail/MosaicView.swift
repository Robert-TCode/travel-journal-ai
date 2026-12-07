import DesignSystem
import Domain
import Foundation
import SwiftUI
import UIKit

/// One day's memories as an uneven grid. Tapping a tile opens the memory.
struct MosaicView: View {
    let rows: [MosaicRow]
    let photoURL: (Entry) -> URL?
    let videoURL: (Entry) -> URL?

    var body: some View {
        VStack(spacing: Spacing.s) {
            ForEach(rows) { row in
                switch row {
                case .feature(let featured, let small, let featureOnLeading):
                    FeatureRowLayout(featureOnLeading: featureOnLeading, spacing: Spacing.s) {
                        tile(featured)
                        ForEach(small) { tile($0) }
                    }
                case .pair(let first, let second):
                    HStack(spacing: Spacing.s) {
                        tile(first).aspectRatio(4 / 3, contentMode: .fit)
                        tile(second).aspectRatio(4 / 3, contentMode: .fit)
                    }
                case .wide(let single) where single.isVisual:
                    tile(single).aspectRatio(3 / 2, contentMode: .fit)
                case .wide(let single):
                    // Words alone: as tall as the text needs, so a short note doesn't sit in a big empty card.
                    tile(single).frame(minHeight: 96)
                }
            }
        }
    }

    private func tile(_ tile: MosaicTile) -> some View {
        NavigationLink(value: EntryRoute(tile.entry)) {
            MosaicTileView(tile: tile, photoURL: photoURL(tile.entry), videoURL: videoURL(tile.entry))
        }
        .buttonStyle(.plain)
    }
}

/// The large tile is two units wide and tall; the two small ones stack beside it, so the row is three units wide.
private struct FeatureRowLayout: Layout {
    let featureOnLeading: Bool
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 300
        return CGSize(width: width, height: 2 * unit(width) + spacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let unit = unit(bounds.width)
        let big = 2 * unit + spacing
        let bigX = featureOnLeading ? bounds.minX : bounds.maxX - big
        let smallX = featureOnLeading ? bounds.maxX - unit : bounds.minX
        subviews.first?.place(at: CGPoint(x: bigX, y: bounds.minY), proposal: ProposedViewSize(width: big, height: big))
        for (index, subview) in subviews.dropFirst().prefix(2).enumerated() {
            let y = bounds.minY + CGFloat(index) * (unit + spacing)
            subview.place(at: CGPoint(x: smallX, y: y), proposal: ProposedViewSize(width: unit, height: unit))
        }
    }

    private func unit(_ width: CGFloat) -> CGFloat { (width - 2 * spacing) / 3 }
}

struct MosaicTileView: View {
    let tile: MosaicTile
    let photoURL: URL?
    let videoURL: URL?

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottomLeading) {
                if tile.hasVoiceNoteBadge {
                    Image(systemName: "waveform")
                        .font(.dsMeta)
                        .foregroundStyle(.white)
                        .padding(Spacing.s)
                        .background(.black.opacity(0.35), in: Circle())
                        .padding(Spacing.s)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private var content: some View {
        let sky = Sky(entry: tile.entry)
        switch tile {
        case .video:
            ZStack {
                if let videoURL {
                    VideoStillFill(url: videoURL)
                } else {
                    sky.gradient
                }
                Image(systemName: "play.fill")
                    .font(.dsTitle)
                    .foregroundStyle(.white)
                    .padding(Spacing.m)
                    .background(.black.opacity(0.35), in: Circle())
            }
        case .photo(let entry):
            ZStack(alignment: .bottomTrailing) {
                if let photoURL {
                    PhotoFill(url: photoURL)
                } else {
                    sky.gradient
                }
                if entry.photoNames.count > 1 {
                    Label("\(entry.photoNames.count)", systemImage: "square.on.square")
                        .font(.dsMeta)
                        .foregroundStyle(.white)
                        .padding(.horizontal, Spacing.s)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.35), in: Capsule())
                        .padding(Spacing.s)
                }
            }
        case .note(let entry):
            words(entry.text, sky: sky, systemImage: nil)
        case .voice(let entry):
            words(entry.transcript ?? "", sky: sky, systemImage: "waveform")
        }
    }

    private func words(_ text: String, sky: Sky, systemImage: String?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.dsTitle)
            }
            Text(text)
                .font(.dsBody)
                .lineLimit(6)
            Spacer(minLength: 0)
        }
        .foregroundStyle(sky.foreground)
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(sky.gradient)
    }

    private var accessibilityText: String {
        let entry = tile.entry
        let words = [entry.text, entry.transcript ?? ""].first { !$0.isEmpty } ?? ""
        switch tile {
        case .video, .photo:
            let kind = (tile.isVideo ? "Video" : "Photo") + (tile.hasVoiceNoteBadge ? " with a voice note" : "")
            return words.isEmpty ? kind : "\(kind): \(words)"
        case .voice: return words.isEmpty ? "Voice note" : "Voice note: \(words)"
        case .note: return words
        }
    }
}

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

/// Opens a memory. Carries IDs, not the entry, so the detail screen follows the stored entry as it changes.
struct EntryRoute: Hashable {
    let entryID: UUID
    let tripID: UUID

    init(entryID: UUID, tripID: UUID) {
        self.entryID = entryID
        self.tripID = tripID
    }

    init(_ entry: Entry) {
        self.init(entryID: entry.id, tripID: entry.tripID)
    }
}
