import DesignSystem
import Domain
import Foundation
import SwiftUI

struct EntryDetailView: View {
    @State private var viewModel: EntryDetailViewModel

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
    }

    @ViewBuilder
    private func header(_ entry: Entry) -> some View {
        let urls = viewModel.photoURLs(of: entry)
        if urls.isEmpty {
            SkyCard(sky: Sky(entry: entry)) {
                Image(systemName: entry.audioName == nil ? "text.quote" : "waveform")
                    .font(.dsDisplay)
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
            .padding(.horizontal, Spacing.l)
        } else {
            TabView {
                ForEach(urls, id: \.self) { url in
                    PhotoFill(url: url)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: urls.count > 1 ? .automatic : .never))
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
            if let transcript = entry.transcript, !transcript.isEmpty {
                Text("“\(transcript)”")
                    .font(.dsBody)
                    .foregroundStyle(Palette.ink)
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
            case .pending:
                StatusLabel("Tagging…", systemImage: "sparkles")
            case .failed:
                StatusLabel(entry.indexingFailureText, systemImage: "tag.slash")
            case .done:
                let topics = viewModel.topics(of: entry)
                if !topics.isEmpty {
                    FlowTags(tags: topics)
                }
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
