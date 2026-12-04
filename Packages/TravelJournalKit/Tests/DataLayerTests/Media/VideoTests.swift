import Foundation
import Testing
@testable import DataLayer

@Suite("Videos")
struct VideoTests {
    /// The model sees a video through these stills, so a real clip must yield all three.
    @Test(.timeLimit(.minutes(1)))
    func aClipGivesThreeKeyframes() async throws {
        let clip = try await TestVideo.make()
        defer { try? FileManager.default.removeItem(at: clip) }

        let frames = await FoundationModelsEntryIndexer.keyframes(of: clip)

        #expect(frames.count == 3)
    }

    @Test func aFileThatIsNotAVideoGivesNoKeyframes() async throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
        try Data("nope".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(await FoundationModelsEntryIndexer.keyframes(of: url).isEmpty)
    }

    /// The picker's temporary file is cleaned up by the app afterwards; the store keeps its own copy.
    @Test func storingAVideoCopiesItAndKeepsTheOriginal() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = FileMediaStore(directory: folder, audioDirectory: folder, videoDirectory: folder.appending(path: "Videos"))
        let original = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).MOV")
        try Data("movie".utf8).write(to: original)
        defer { try? FileManager.default.removeItem(at: original) }

        let name = try await store.storeVideo(copyingFrom: original)

        #expect(name.hasSuffix(".mov"))
        #expect(try Data(contentsOf: store.videoURL(named: name)) == Data("movie".utf8))
        #expect(FileManager.default.fileExists(atPath: original.path(percentEncoded: false)))
    }
}
