import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The system camera. A custom camera UI is out of scope: this keeps capture familiar and one tap away.
/// Opens straight in photo or video mode, so the user never picks the mode once the camera is up.
struct CameraPicker: UIViewControllerRepresentable {
    enum Mode: Identifiable {
        case photo, video

        var id: Self { self }
    }

    let mode: Mode
    let onPhoto: (Data) -> Void
    let onVideo: (URL) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        switch mode {
        case .photo:
            picker.mediaTypes = [UTType.image.identifier]
        case .video:
            picker.mediaTypes = [UTType.movie.identifier]
            picker.cameraCaptureMode = .video
            // A memory, not a film: short clips keep the store and the indexing light.
            picker.videoMaximumDuration = 60
            picker.videoQuality = .typeHigh
        }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker

        init(parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let movie = info[.mediaURL] as? URL {
                // The camera's file is deleted after this call, so keep a copy.
                let copy = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).\(movie.pathExtension)")
                if (try? FileManager.default.copyItem(at: movie, to: copy)) != nil {
                    parent.onVideo(copy)
                }
            } else if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.9) {
                parent.onPhoto(data)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
