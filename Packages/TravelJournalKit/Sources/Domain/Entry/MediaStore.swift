import Foundation

/// Keeps the user's photos inside the app, so a memory never depends on the photo library.
public protocol MediaStore: Sendable {
    /// Stores the photo as given and returns its file name.
    func storePhoto(_ data: Data) async throws -> String

    func photoURL(named name: String) -> URL

    /// For photos stored for an entry that then failed to save; best effort.
    func deletePhoto(named name: String) async

    /// Copies a recording into the store and returns its file name; the original stays, so a failed save can retry.
    func storeAudio(copyingFrom url: URL) async throws -> String

    func audioURL(named name: String) -> URL

    /// For audio stored for an entry that then failed to save; best effort.
    func deleteAudio(named name: String) async

    /// Copies a video into the store and returns its file name; the original stays where it was.
    func storeVideo(copyingFrom url: URL) async throws -> String

    func videoURL(named name: String) -> URL

    /// For a video stored for an entry that then failed to save; best effort.
    func deleteVideo(named name: String) async
}
