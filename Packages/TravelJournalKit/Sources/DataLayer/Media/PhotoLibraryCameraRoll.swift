import Domain
import Foundation
import OSLog
import Photos

/// Add-only access: the app can put photos into the library but never read it.
public struct PhotoLibraryCameraRoll: CameraRoll {
    private static let logger = Logger(subsystem: "TravelJournal", category: "media")

    public init() {}

    public func savePhoto(_ data: Data) async {
        await save("photo") { request in
            request.addResource(with: .photo, data: data, options: nil)
        }
    }

    public func saveVideo(at url: URL) async {
        await save("video") { request in
            request.addResource(with: .video, fileURL: url, options: nil)
        }
    }

    private func save(_ kind: String, _ addResource: @escaping @Sendable (PHAssetCreationRequest) -> Void) async {
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else {
            Self.logger.info("\(kind) not copied to Photos: no permission")
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                addResource(PHAssetCreationRequest.forAsset())
            }
        } catch {
            Self.logger.error("\(kind) not copied to Photos: \(error.localizedDescription)")
        }
    }
}
