import DesignSystem
import PhotosUI
import SwiftUI

/// Camera (when the device has one), library and voice. Photos come back as their original bytes,
/// videos as a temporary file the app owns.
struct CaptureActionButtons: View {
    let onPhoto: (Data) async -> Void
    let onVideo: (URL) async -> Void
    let onVoice: () -> Void
    /// With media in the composer, the voice note is recorded for it rather than as an entry of its own.
    var voiceJoinsMedia = false

    @State private var isShowingCamera = false
    @State private var selection: [PhotosPickerItem] = []

    var body: some View {
        HStack(spacing: Spacing.s) {
            if CameraPicker.isAvailable {
                Button("Camera", systemImage: "camera") { isShowingCamera = true }
            }
            PhotosPicker(selection: $selection, maxSelectionCount: 4, matching: .any(of: [.images, .videos])) {
                Label("Photos and videos", systemImage: "photo.on.rectangle")
            }
            Button(
                voiceJoinsMedia ? "Add a voice note to this memory" : "Voice note",
                systemImage: voiceJoinsMedia ? "mic.badge.plus" : "mic",
                action: onVoice
            )
        }
        .buttonStyle(.dsIconAction)
        .fullScreenCover(isPresented: $isShowingCamera) {
            CameraPicker(
                onPhoto: { data in Task { await onPhoto(data) } },
                onVideo: { url in Task { await onVideo(url) } }
            )
            .ignoresSafeArea()
        }
        .onChange(of: selection) { _, items in
            guard !items.isEmpty else { return }
            selection = []
            Task {
                for item in items {
                    if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                        if let movie = try? await item.loadTransferable(type: PickedMovie.self) {
                            await onVideo(movie.url)
                        }
                    } else if let data = try? await item.loadTransferable(type: Data.self) {
                        await onPhoto(data)
                    }
                }
            }
        }
    }
}
