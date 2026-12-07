import Domain
import Foundation
import Synchronization

final class SpyCameraRoll: CameraRoll {
    private let saved = Mutex<(photos: [Data], videos: [URL])>(([], []))

    var photos: [Data] { saved.withLock { $0.photos } }
    var videos: [URL] { saved.withLock { $0.videos } }

    func savePhoto(_ data: Data) async {
        saved.withLock { $0.photos.append(data) }
    }

    func saveVideo(at url: URL) async {
        saved.withLock { $0.videos.append(url) }
    }
}
