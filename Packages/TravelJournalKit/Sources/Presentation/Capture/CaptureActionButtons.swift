import DesignSystem
import SwiftUI

/// Photo, video and voice. Memories are taken live, not imported: photos come back as their original bytes,
/// videos as a temporary file the app owns.
struct CaptureActionButtons: View {
    let onPhoto: (Data) async -> Void
    let onVideo: (URL) async -> Void
    /// Nil hides the button: with media in the composer, the inline prompt under it records the voice note instead.
    let onVoice: (() -> Void)?

    @State private var camera: CameraPicker.Mode?

    var body: some View {
        HStack(spacing: Spacing.s) {
            if CameraPicker.isAvailable {
                Button("Photo", systemImage: "camera") { camera = .photo }
                Button("Video", systemImage: "video") { camera = .video }
            }
            if let onVoice {
                Button("Voice note", systemImage: "mic", action: onVoice)
            }
        }
        .buttonStyle(.dsIconAction)
        .fullScreenCover(item: $camera) { mode in
            CameraPicker(
                mode: mode,
                onPhoto: { data in Task { await onPhoto(data) } },
                onVideo: { url in Task { await onVideo(url) } }
            )
            .ignoresSafeArea()
        }
    }
}
