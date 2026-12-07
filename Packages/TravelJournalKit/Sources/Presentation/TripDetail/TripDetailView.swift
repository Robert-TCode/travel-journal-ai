import DesignSystem
import Domain
import Foundation
import SwiftUI

struct TripDetailView: View {
    @State private var viewModel: TripDetailViewModel

    init(trip: Trip, dependencies: AppDependencies) {
        _viewModel = State(initialValue: TripDetailViewModel(trip: trip, dependencies: dependencies))
    }

    var body: some View {
        GeometryReader { proxy in
            content(topInset: proxy.safeAreaInsets.top)
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        // Memories scrolled under the back button fade out instead of showing through it.
        .scrollEdgeEffectStyle(.hard, for: .top)
        .task { await viewModel.observeEntries() }
    }

    /// The sky runs up under the status bar and the back button, as on the capture screen;
    /// the title is pushed down by the same inset so the button never covers it.
    private func content(topInset: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SkyHeader(title: viewModel.trip.name, subtitle: subtitle, sky: viewModel.sky, topInset: topInset)
                VStack(alignment: .leading, spacing: Spacing.l) {
                    if viewModel.entries.isEmpty {
                        Text("No memories in this trip yet.")
                            .font(.dsBody)
                            .foregroundStyle(Palette.secondaryInk)
                    } else {
                        StorySection(viewModel: viewModel)
                        memories
                    }
                }
                .padding(Spacing.l)
            }
        }
        .ignoresSafeArea(edges: .top)
        .dsScreenBackground()
    }

    private var subtitle: String {
        let count = viewModel.entries.count
        let parts = [viewModel.trip.dateRangeText, "\(count) \(count == 1 ? "memory" : "memories")"] + viewModel.places.prefix(3)
        return parts.joined(separator: " · ")
    }

    private var memories: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ForEach(viewModel.days()) { day in
                VStack(alignment: .leading, spacing: Spacing.s) {
                    SectionHeader("Day \(day.number) · \(day.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))")
                    MosaicView(rows: MosaicLayout.rows(for: day.entries), photoURL: viewModel.photoURL(for:), videoURL: viewModel.videoURL(for:))
                }
            }
        }
    }
}

private struct StorySection: View {
    let viewModel: TripDetailViewModel
    /// A long story starts folded, so the trip's own memories stay near the top.
    @State private var isStoryExpanded = false
    private static let foldedLines = 5

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if let story = viewModel.story {
                storyCard(story)
                ForEach(viewModel.highlights, id: \.entry.id) { item in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(item.highlight.caption)
                            .font(.dsMeta)
                            .foregroundStyle(Palette.secondaryInk)
                        NavigationLink(value: EntryRoute(item.entry)) {
                            RecentEntryRow(entry: item.entry, photoURL: viewModel.photoURL(for: item.entry), videoURL: viewModel.videoURL(for: item.entry))
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                tellButton(title: "Tell the story")
            }
            if let failure = viewModel.storyFailure {
                StatusLabel(message(for: failure), systemImage: "exclamationmark.triangle")
            }
        }
    }

    private func storyCard(_ story: TripStory) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(story.title)
                .font(.dsTitle)
                .foregroundStyle(Palette.ink)
            Text(story.text)
                .font(.dsBody)
                .foregroundStyle(Palette.ink)
                .lineLimit(isStoryExpanded ? nil : Self.foldedLines)
            if isFoldable(story) {
                Button(isStoryExpanded ? "Show less" : "Read more") {
                    withAnimation { isStoryExpanded.toggle() }
                }
                .font(.dsMeta)
                .foregroundStyle(Palette.accent)
            }
            StatusLabel("Written \(location(of: story.writer))", systemImage: story.writer == .onDevice ? "iphone" : "cloud")
            if !viewModel.storyIsCurrent {
                StatusLabel("New memories since this story.", systemImage: "sparkles")
                tellButton(title: "Update story")
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsSurface()
    }

    @ViewBuilder
    private func tellButton(title: String) -> some View {
        if viewModel.isWritingStory {
            HStack(spacing: Spacing.s) {
                ProgressView()
                Text("Writing your story \(location(of: viewModel.writer))…")
                    .font(.dsMeta)
                    .foregroundStyle(Palette.secondaryInk)
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Button(title) { Task { await viewModel.tellStory() } }
                    .buttonStyle(.dsPrimary)
                Text(disclosure(viewModel.writer, updating: viewModel.story != nil))
                    .font(.dsMeta)
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
    }

    /// About five lines' worth on an iPhone; a shorter story has nothing to fold.
    private func isFoldable(_ story: TripStory) -> Bool {
        story.text.count > 280 || story.text.contains("\n")
    }

    private func location(of writer: TripStory.Writer) -> String {
        switch writer {
        case .onDevice: "on this iPhone"
        case .privateCloudCompute: "with Private Cloud Compute"
        case .claude: "by Claude"
        }
    }

    /// Shown before the tap, so the user knows where their notes go before they go anywhere.
    /// It names what the tap writes: under a story by another model, "written on this iPhone" read as being about that story.
    private func disclosure(_ writer: TripStory.Writer, updating: Bool) -> String {
        let what = updating ? "the update" : "the story"
        return switch writer {
        case .onDevice: "\(updating ? "The update" : "The story") is written on this iPhone. Nothing leaves it."
        case .privateCloudCompute: "Your notes are sent to Apple's Private Cloud Compute to write \(what)."
        case .claude: "Your notes for this trip are sent through the app's relay to Anthropic's Claude to write \(what). Photos stay on your iPhone."
        }
    }

    private func message(for failure: TripStoryError) -> String {
        switch failure {
        case .tooLong: "This trip is too long to tell on this iPhone."
        case .notReady: "Apple Intelligence is busy or not ready. Try again in a moment."
        case .unsupportedLanguage: "Stories can only be written from English notes for now."
        case .declined: "Couldn't write a story for this trip."
        case .noEntries: "Add a memory first, then tell the story."
        case .offline: "No connection. Claude needs the internet to write the story."
        case .cloudAccessDenied: "The app couldn't sign in to Claude, so the story can't be written."
        case .unexpected: "Couldn't write the story this time."
        }
    }
}

#Preview {
    NavigationStack {
        TripDetailView(trip: PreviewTripRepository.sampleTrips[0], dependencies: .preview())
    }
}
