import Foundation

/// Deletes a memory for good: its record (and search entry, through the repository) first, then its files.
/// In that order a failure never leaves an entry pointing at missing files; at worst a file is left behind unused.
/// The copy in the photo library stays: it is the user's, outside the app.
public struct EntryDeletion: Sendable {
    private let entries: any EntryRepository
    private let media: any MediaStore

    public init(entries: any EntryRepository, media: any MediaStore) {
        self.entries = entries
        self.media = media
    }

    public func delete(_ entry: Entry) async throws {
        try await entries.delete(entryID: entry.id)
        for name in entry.photoNames {
            await media.deletePhoto(named: name)
        }
        if let audioName = entry.audioName {
            await media.deleteAudio(named: audioName)
        }
        if let videoName = entry.videoName {
            await media.deleteVideo(named: videoName)
        }
    }
}
