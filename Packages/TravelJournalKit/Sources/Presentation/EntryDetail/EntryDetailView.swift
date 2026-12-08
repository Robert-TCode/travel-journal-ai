import AVKit
import DesignSystem
import Domain
import Foundation
import SwiftUI

struct EntryDetailView: View {
    @State private var viewModel: EntryDetailViewModel
    @State private var isRecordingVoice = false
    @State private var confirmingDelete = false
    @State private var isEditingNote = false
    @Environment(LiveIndexing.self) private var live: LiveIndexing?
    @Environment(\.dismiss) private var dismiss

    init(route: EntryRoute, dependencies: AppDependencies) {
        _viewModel = State(initialValue: EntryDetailViewModel(route: route, dependencies: dependencies))
    }

    var body: some View {
        ScrollView {
            if let entry = viewModel.entry {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    header(entry)
                    details(entry)
                        .padding(.horizontal, Spacing.l)
                }
                .padding(.bottom, Spacing.xl)
            }
        }
        .dsScreenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.observeEntry() }
        .toolbar {
            if viewModel.entry != nil {
                Menu("More", systemImage: "ellipsis") {
                    Button("Delete Memory", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                }
            }
        }
        .confirmationDialog("Delete this memory?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Memory", role: .destructive) {
                Task { await viewModel.delete() }
            }
        } message: {
            Text("It's removed from this trip and from search. Copies in your photo library stay.")
        }
        .alert("Couldn't delete this memory.", isPresented: $viewModel.deleteFailed) {
            Button("OK", role: .cancel) {}
        }
        .onChange(of: viewModel.didDelete) { _, deleted in
            if deleted { dismiss() }
        }
        .sheet(isPresented: $isEditingNote) {
            NoteEditSheet(initialText: viewModel.entry?.text ?? "", allowsEmpty: viewModel.noteCanBeEmpty) { text in
                await viewModel.saveNote(text)
            }
        }
        .sheet(isPresented: $isRecordingVoice) {
            VoiceRecorderView(
                recording: viewModel.voice,
                hint: "It's added to this memory and transcribed on your iPhone."
            ) {
                await viewModel.attachVoiceNote()
            }
            .presentationDetents([.medium])
        }
    }

    @ViewBuilder
    private func header(_ entry: Entry) -> some View {
        let urls = viewModel.photoURLs(of: entry)
        let video = viewModel.videoURL(of: entry)
        if showsTextInHeader(entry) {
            SkyCard(sky: Sky(entry: entry)) {
                Text(entry.text)
                    .font(.dsBody)
                    .textSelection(.enabled)
            }
            .padding(.horizontal, Spacing.l)
        } else if urls.isEmpty && video == nil {
            SkyCard(sky: Sky(entry: entry)) {
                Image(systemName: entry.audioName == nil ? "text.quote" : "waveform")
                    .font(.dsDisplay)
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
            .padding(.horizontal, Spacing.l)
        } else {
            TabView {
                if let video {
                    EntryVideoPlayer(url: video)
                }
                ForEach(urls, id: \.self) { url in
                    PhotoFill(url: url)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: urls.count + (video == nil ? 0 : 1) > 1 ? .automatic : .never))
            .frame(height: 380)
        }
    }

    private func tagEditor(_ entry: Entry) -> some View {
        TagEditor(
            tags: viewModel.topics(of: entry),
            onAdd: { await viewModel.addTag($0) },
            onRemove: { await viewModel.removeTag($0) }
        )
    }

    /// A note with nothing else to show reads inside its own sky, like its tile in the mosaic, rather than under an empty card.
    private func showsTextInHeader(_ entry: Entry) -> Bool {
        entry.photoNames.isEmpty && entry.videoName == nil && entry.audioName == nil && !entry.text.isEmpty
    }

    private func details(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if !entry.text.isEmpty && !showsTextInHeader(entry) {
                Text(entry.text)
                    .font(.dsBody)
                    .foregroundStyle(Palette.ink)
                    .textSelection(.enabled)
            }
            if let audio = viewModel.audioURL(of: entry) {
                VoiceNotePlayer(url: audio)
            }
            if let transcript = entry.transcript, !transcript.isEmpty {
                Text("“\(transcript)”")
                    .font(.dsBody)
                    .foregroundStyle(Palette.ink)
                    .textSelection(.enabled)
            }
            if let speech = entry.spokenInVideo {
                Label("“\(speech)”", systemImage: "video")
                    .font(.dsMeta)
                    .foregroundStyle(Palette.secondaryInk)
                    .textSelection(.enabled)
            }
            HStack(spacing: Spacing.s) {
                Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                if let mood = viewModel.mood(of: entry) {
                    MoodLabel(mood)
                }
            }
            .font(.dsMeta)
            .foregroundStyle(Palette.secondaryInk)
            if let place = viewModel.place(of: entry) {
                Label(place, systemImage: "mappin.and.ellipse")
                    .font(.dsMeta)
                    .foregroundStyle(Palette.secondaryInk)
            }
            switch entry.indexingStatus {
            case .pending where live?.isIndexing(entry) == true:
                StatusLabel("Tagging…", systemImage: "sparkles")
            case .pending:
                StatusLabel("Tags will follow", systemImage: "clock")
            case .failed:
                StatusLabel(entry.indexingFailureText, systemImage: "tag.slash")
                tagEditor(entry)
            case .done:
                tagEditor(entry)
            }
            if viewModel.tagEditFailed {
                StatusLabel("Couldn't change the tags. Try again.", systemImage: "exclamationmark.triangle")
            }
            if viewModel.canEditNote {
                Button(entry.text.isEmpty ? "Add a note" : "Edit note", systemImage: entry.text.isEmpty ? "text.badge.plus" : "pencil") {
                    isEditingNote = true
                }
                .buttonStyle(.dsTextAction)
            }
            if viewModel.canAddVoiceNote {
                Button("Add a voice note", systemImage: "mic.badge.plus") { isRecordingVoice = true }
                    .buttonStyle(.dsSecondary)
            }
            ForEach(Array(entry.savedAnswers.enumerated()), id: \.offset) { _, saved in
                AnswerCard(answer: saved, label: "Saved from Claude · \(saved.createdAt.formatted(.dateTime.day().month(.abbreviated)))")
            }
            if viewModel.canAsk {
                AskSection(viewModel: viewModel)
                    .padding(.top, Spacing.s)
            }
            if viewModel.attachFailed {
                StatusLabel("Couldn't add the voice note. Try again.", systemImage: "exclamationmark.triangle")
            } else if viewModel.voice.tooShort {
                StatusLabel("Too short to save. Speak a little longer.", systemImage: "waveform.slash")
            }
        }
    }
}

/// Writes or rewrites a memory's words. Save waits for the store, so a failure keeps the sheet and what was typed.
private struct NoteEditSheet: View {
    /// False for a memory that is only words: emptying it would leave nothing to remember.
    let allowsEmpty: Bool
    let onSave: (String) async -> Bool
    @State private var text: String
    @State private var isSaving = false
    @State private var saveFailed = false
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(initialText: String, allowsEmpty: Bool, onSave: @escaping (String) async -> Bool) {
        _text = State(initialValue: initialText)
        self.allowsEmpty = allowsEmpty
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.m) {
                NoteEditor(text: $text, placeholder: "What happened?", isFocused: $isFocused)
                if saveFailed {
                    StatusLabel("Couldn't save the note. Try again.", systemImage: "exclamationmark.triangle")
                }
            }
            .padding(Spacing.l)
            .frame(maxHeight: .infinity, alignment: .top)
            .dsScreenBackground()
            .navigationTitle("Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        isFocused = false
                        isSaving = true
                        saveFailed = false
                        Task {
                            if await onSave(text) { dismiss() } else { saveFailed = true }
                            isSaving = false
                        }
                    }
                    .disabled(isSaving || !canSave)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { isFocused = true }
    }

    private var canSave: Bool {
        allowsEmpty || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Tags stay quiet until the user asks to edit them, so a memory doesn't read like a form.
private struct TagEditor: View {
    let tags: [String]
    let onAdd: (String) async -> Void
    let onRemove: (String) async -> Void
    @State private var isEditing = false
    @State private var newTag = ""
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if !tags.isEmpty {
                FlowTags(tags: tags, onRemove: isEditing ? { tag in Task { await onRemove(tag) } } : nil)
            }
            if isEditing {
                HStack(spacing: Spacing.m) {
                    TextField("Add a tag", text: $newTag)
                        .font(.dsMeta)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($isFieldFocused)
                        .onSubmit { addTypedTag(keepEditing: true) }
                        .padding(.horizontal, Spacing.s)
                        .padding(.vertical, Spacing.xs)
                        .background(Palette.fill, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                    Button("Done") { addTypedTag(keepEditing: false) }
                        .buttonStyle(.dsTextAction)
                }
            } else {
                Button(tags.isEmpty ? "Add tags" : "Edit tags", systemImage: "tag") {
                    isEditing = true
                    isFieldFocused = true
                }
                .buttonStyle(.dsTextAction)
            }
        }
    }

    /// "Done" also keeps a tag typed but not submitted, so nothing written is silently lost.
    private func addTypedTag(keepEditing: Bool) {
        let tag = newTag
        newTag = ""
        isEditing = keepEditing
        isFieldFocused = keepEditing
        guard !tag.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        Task { await onAdd(tag) }
    }
}

/// Tags that wrap onto as many lines as they need.
private struct FlowTags: View {
    let tags: [String]
    var onRemove: ((String) -> Void)?

    var body: some View {
        WrappingLayout(spacing: Spacing.xs) {
            ForEach(tags, id: \.self) { tag in
                TagChip(tag, onRemove: onRemove.map { remove in { remove(tag) } })
            }
        }
    }
}

private struct WrappingLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func rows(for subviews: Subviews, width: CGFloat) -> [(indices: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(indices: [Int], width: CGFloat, height: CGFloat)] = []
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if let last = rows.last, last.width + spacing + size.width <= width {
                rows[rows.count - 1] = (last.indices + [index], last.width + spacing + size.width, max(last.height, size.height))
            } else {
                rows.append(([index], size.width, size.height))
            }
        }
        return rows
    }
}

/// Keeps one player for the screen's life: a new one on every redraw (tags arriving, say) would restart the video.
/// Sized to the clip's own shape, so a phone-held vertical video has no black bars beside it.
private struct EntryVideoPlayer: View {
    let url: URL
    @State private var player: AVPlayer
    @State private var aspectRatio: CGFloat?

    init(url: URL) {
        self.url = url
        _player = State(initialValue: AVPlayer(url: url))
    }

    var body: some View {
        VideoPlayer(player: player)
            .aspectRatio(aspectRatio, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .opacity(aspectRatio == nil ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task { aspectRatio = await Self.displayedAspectRatio(of: url) ?? 16 / 9 }
            .onDisappear { player.pause() }
    }

    /// The recorded size turned the way the clip is shown: a portrait video is stored landscape plus a rotation.
    private static func displayedAspectRatio(of url: URL) async -> CGFloat? {
        guard let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
              let (size, transform) = try? await track.load(.naturalSize, .preferredTransform) else { return nil }
        let shown = size.applying(transform)
        guard shown.width != 0, shown.height != 0 else { return nil }
        return abs(shown.width) / abs(shown.height)
    }
}
