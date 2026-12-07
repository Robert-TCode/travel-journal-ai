import Foundation

/// The user's photo library. What the in-app camera takes lands there too, as with the system Camera,
/// so a memory is never only inside this app.
/// Best effort: without permission nothing is copied, and capture carries on.
public protocol CameraRoll: Sendable {
    func savePhoto(_ data: Data) async
    func saveVideo(at url: URL) async
}
