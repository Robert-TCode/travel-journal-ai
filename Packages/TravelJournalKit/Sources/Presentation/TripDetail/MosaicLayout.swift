import Domain
import Foundation

/// One memory in the mosaic: its video, else its first photo, else its words on its sky.
enum MosaicTile: Identifiable, Equatable {
    case video(Entry)
    case photo(Entry)
    case note(Entry)
    case voice(Entry)

    init(_ entry: Entry) {
        if entry.videoName != nil {
            self = .video(entry)
        } else if !entry.photoNames.isEmpty {
            self = .photo(entry)
        } else if entry.audioName != nil {
            self = .voice(entry)
        } else {
            self = .note(entry)
        }
    }

    var entry: Entry {
        switch self {
        case .video(let entry), .photo(let entry), .note(let entry), .voice(let entry): entry
        }
    }

    var id: UUID { entry.id }
    var isVideo: Bool {
        if case .video = self { true } else { false }
    }

    /// A photo or video tile hides that the memory also has a recording; the badge tells.
    var hasVoiceNoteBadge: Bool {
        isVisual && entry.audioName != nil
    }

    /// Photos and videos are the ones worth the large spot.
    var isVisual: Bool {
        switch self {
        case .video, .photo: true
        case .note, .voice: false
        }
    }
}

/// A row of the mosaic: an uneven grid that still reads in time order.
enum MosaicRow: Identifiable, Equatable {
    /// One large tile beside two small ones stacked; the large side alternates so the page doesn't look like a table.
    case feature(MosaicTile, small: [MosaicTile], featureOnLeading: Bool)
    case pair(MosaicTile, MosaicTile)
    /// A single memory, full width.
    case wide(MosaicTile)

    var id: UUID {
        switch self {
        case .feature(let tile, _, _), .pair(let tile, _), .wide(let tile): tile.id
        }
    }

    var tiles: [MosaicTile] {
        switch self {
        case .feature(let tile, let small, _): [tile] + small
        case .pair(let first, let second): [first, second]
        case .wide(let tile): [tile]
        }
    }
}

enum MosaicLayout {
    /// Lays out one day's entries, oldest first, three at a time: a photo or video, when there is one, takes the large spot.
    /// The tail ends in a pair or a single wide tile, and four become two pairs rather than a group and a leftover.
    static func rows(for entries: [Entry]) -> [MosaicRow] {
        var tiles = entries.sorted { $0.createdAt < $1.createdAt }.map(MosaicTile.init)
        var rows: [MosaicRow] = []
        var featureOnLeading = true
        while !tiles.isEmpty {
            switch tiles.count {
            case 1:
                rows.append(.wide(tiles.removeFirst()))
            case 2, 4:
                rows.append(.pair(tiles.removeFirst(), tiles.removeFirst()))
            default:
                var group = Array(tiles.prefix(3))
                tiles.removeFirst(3)
                let featured = group.remove(at: group.firstIndex(where: \.isVisual) ?? 0)
                rows.append(.feature(featured, small: group, featureOnLeading: featureOnLeading))
                featureOnLeading.toggle()
            }
        }
        return rows
    }
}
