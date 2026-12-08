import DesignSystem
import Domain
import SwiftUI

/// Saving never depends on Apple Intelligence; availability only decides whether smart tags will follow.
struct NoteComposerView: View {
    @Bindable var viewModel: CaptureViewModel
    let trip: Trip
    let onEndTrip: () -> Void
    @FocusState private var isEditingNote: Bool
    @State private var isRecordingVoice = false

    /// The header wears the sky of the latest memory, or of this hour before the first one.
    private var sky: Sky {
        viewModel.recentEntries.first.map { Sky(entry: $0) } ?? Sky(at: .now)
    }

    var body: some View {
        VStack(spacing: 0) {
            SkyHeader(title: trip.name, subtitle: subtitle, sky: sky) {
                Button("End trip", action: onEndTrip)
                    .buttonStyle(.dsTextAction(on: sky))
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    if case .unavailable(let reason) = viewModel.availability {
                        SmartTagsUnavailableBanner(reason: reason)
                    }
                    composer
                    saveStatus
                    if !viewModel.recentEntries.isEmpty {
                        recent
                    }
                }
                .padding(Spacing.l)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .animation(.default, value: sky)
        // Leaving mid-sentence keeps what was said with the photo rather than dropping it.
        .onDisappear {
            if viewModel.voice.isRecording && viewModel.hasPendingVisuals {
                Task { await viewModel.finishRecording() }
            }
        }
        .sheet(isPresented: $isRecordingVoice) {
            VoiceRecorderView(recording: viewModel.voice) {
                await viewModel.finishRecording()
            }
                .presentationDetents([.medium])
        }
    }

    private var subtitle: String {
        let day = "Day \(trip.dayNumber(of: .now))"
        guard let place = viewModel.recentEntries.first?.placeName else { return day }
        return "\(day) · \(place)"
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            NoteEditor(
                text: $viewModel.noteText,
                placeholder: viewModel.hasPendingVisuals ? "Add a caption (optional)" : "What happened?",
                isFocused: $isEditingNote
            )
            if viewModel.hasPendingVisuals || viewModel.pendingVoiceNote != nil {
                PendingPhotosStrip(
                    photos: viewModel.pendingPhotos,
                    video: viewModel.pendingVideo,
                    hasVoiceNote: viewModel.pendingVoiceNote != nil,
                    onRemove: viewModel.removePhoto,
                    onRemoveVideo: viewModel.removeVideo,
                    onRemoveVoiceNote: viewModel.removeVoiceNote
                )
            }
            if viewModel.offersVoicePrompt {
                InlineVoiceNote(voice: viewModel.voice, subject: viewModel.pendingSubject) {
                    await viewModel.finishRecording()
                }
            }
            HStack(spacing: Spacing.s) {
                CaptureActionButtons(
                    onPhoto: { data in await viewModel.addPhoto(data) },
                    onVideo: { url in await viewModel.addVideo(at: url) },
                    onVoice: viewModel.hasPendingVisuals ? nil : { isRecordingVoice = true }
                )
                Spacer()
                saveButton
            }
        }
        .padding(Spacing.m)
        .dsSurface()
    }

    private var saveButton: some View {
        Button {
            // A focused TextEditor can write its text back after we clear it; end editing first.
            isEditingNote = false
            Task { await viewModel.save() }
        } label: {
            if viewModel.isSaving {
                ProgressView()
                    .tint(Palette.onInk)
            } else {
                Text("Save")
            }
        }
        .buttonStyle(.dsPrimary)
        .disabled(!viewModel.canSave)
    }

    @ViewBuilder
    private var saveStatus: some View {
        if viewModel.didSave {
            // With smart tags off, the banner above already says why no tags come; promising them would contradict it.
            StatusLabel(viewModel.availability == .available ? "Saved. Tags will follow." : "Saved.", systemImage: "checkmark.circle")
        } else if viewModel.voice.tooShort && !viewModel.hasPendingVisuals {
            StatusLabel("Too short to save. Speak a little longer.", systemImage: "waveform.slash")
        } else if viewModel.saveFailed {
            StatusLabel("Couldn't save. Try again.", systemImage: "exclamationmark.triangle")
        }
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader("Recent")
            ForEach(viewModel.recentEntries) { entry in
                NavigationLink(value: EntryRoute(entry)) {
                    RecentEntryRow(entry: viewModel.displayed(entry), photoURL: viewModel.photoURL(for: entry), videoURL: viewModel.videoURL(for: entry))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
