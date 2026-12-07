import AVKit
import DesignSystem
import Domain
import Foundation
import SwiftUI

struct EntryDetailView: View {
    @State private var viewModel: EntryDetailViewModel
    @State private var isRecordingVoice = false
    @Environment(LiveIndexing.self) private var live: LiveIndexing?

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
        if urls.isEmpty && video == nil {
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

    private func details(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if !entry.text.isEmpty {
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
            case .done:
                let topics = viewModel.topics(of: entry)
                if !topics.isEmpty {
                    FlowTags(tags: topics)
                }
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

/// Tags that wrap onto as many lines as they need.
private struct FlowTags: View {
    let tags: [String]

    var body: some View {
        WrappingLayout(spacing: Spacing.xs) {
            ForEach(tags, id: \.self) { TagChip($0) }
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
private struct EntryVideoPlayer: View {
    @State private var player: AVPlayer

    init(url: URL) {
        _player = State(initialValue: AVPlayer(url: url))
    }

    var body: some View {
        VideoPlayer(player: player)
            .onDisappear { player.pause() }
    }
}
