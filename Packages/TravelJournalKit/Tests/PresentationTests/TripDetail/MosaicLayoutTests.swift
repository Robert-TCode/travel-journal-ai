import Domain
import Foundation
import Testing
@testable import Presentation

@Suite("Mosaic layout")
struct MosaicLayoutTests {
    private let tripID = UUID()

    private func note(_ minute: Int) -> Entry {
        Entry(tripID: tripID, text: "note \(minute)", createdAt: Date(timeIntervalSince1970: Double(minute) * 60))
    }

    private func photo(_ minute: Int) -> Entry {
        Entry(tripID: tripID, text: "", photoNames: ["\(minute).jpg"], createdAt: Date(timeIntervalSince1970: Double(minute) * 60))
    }

    private func shape(_ rows: [MosaicRow]) -> [String] {
        rows.map { row in
            switch row {
            case .feature(_, _, let leading): leading ? "feature-leading" : "feature-trailing"
            case .pair: "pair"
            case .wide: "wide"
            }
        }
    }

    @Test(arguments: [
        (1, ["wide"]),
        (2, ["pair"]),
        (3, ["feature-leading"]),
        (4, ["pair", "pair"]),
        (5, ["feature-leading", "pair"]),
        (6, ["feature-leading", "feature-trailing"]),
        (7, ["feature-leading", "pair", "pair"]),
    ] as [(Int, [String])])
    func groupsEntriesIntoRows(count: Int, expected: [String]) {
        let entries = (0..<count).map(note)

        #expect(shape(MosaicLayout.rows(for: entries)) == expected)
    }

    @Test func keepsEveryEntryOnceInTimeOrder() {
        let entries = [note(5), note(1), note(3), note(2), note(4)]

        let tiles = MosaicLayout.rows(for: entries).flatMap(\.tiles)

        #expect(tiles.map(\.entry.text) == ["note 1", "note 2", "note 3", "note 4", "note 5"])
    }

    @Test func aPhotoTakesTheLargeSpot() {
        let rows = MosaicLayout.rows(for: [note(1), note(2), photo(3)])

        guard case .feature(let featured, let small, _) = rows.first else {
            Issue.record("Expected a feature row")
            return
        }
        #expect(featured.isVisual)
        #expect(small.map(\.entry.text) == ["note 1", "note 2"])
    }

    @Test func anEntryIsShownByWhatItHas() {
        if case .photo = MosaicTile(photo(1)) {} else { Issue.record("Expected a photo tile") }
        if case .video = MosaicTile(Entry(tripID: tripID, text: "", photoNames: ["p.jpg"], videoName: "v.mov")) {} else {
            Issue.record("Expected a video tile: the video wins over its photos")
        }
        if case .voice = MosaicTile(Entry(tripID: tripID, text: "", audioName: "a.m4a")) {} else { Issue.record("Expected a voice tile") }
        if case .note = MosaicTile(note(1)) {} else { Issue.record("Expected a note tile") }
    }

    /// The photo hides the recording, so the tile carries a badge; a voice tile already shows it is one.
    @Test func onlyAPhotoOrVideoWithARecordingWearsTheVoiceBadge() {
        #expect(MosaicTile(Entry(tripID: tripID, text: "", photoNames: ["p.jpg"], audioName: "a.m4a")).hasVoiceNoteBadge)
        #expect(!MosaicTile(photo(1)).hasVoiceNoteBadge)
        #expect(!MosaicTile(Entry(tripID: tripID, text: "", audioName: "a.m4a")).hasVoiceNoteBadge)
    }
}
