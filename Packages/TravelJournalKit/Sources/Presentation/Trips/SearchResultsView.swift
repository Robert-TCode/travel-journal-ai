import DesignSystem
import Domain
import Foundation
import SwiftUI

struct SearchResultsView: View {
    let state: TripsViewModel.SearchState
    /// Says where the question went, so the copy never claims "on this iPhone" for a Claude search.
    var usedCloud = false
    let photoURL: (Entry) -> URL?
    var videoURL: (Entry) -> URL? = { _ in nil }

    var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case .searching:
            HStack(spacing: Spacing.s) {
                ProgressView()
                Text(usedCloud ? "Asking Claude about your memories…" : "Searching your memories on this iPhone…")
                    .font(.dsMeta)
                    .foregroundStyle(Palette.secondaryInk)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, Spacing.xl)
        case .results(let results) where results.isEmpty:
            message("Nothing in your journal matches that.", detail: "Try other words, a place or a trip name.")
        case .results(let results):
            VStack(alignment: .leading, spacing: Spacing.s) {
                ForEach(results) { result in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        if let tripName = result.tripName {
                            Text(tripName.uppercased())
                                .font(.dsMeta)
                                .foregroundStyle(Palette.secondaryInk)
                        }
                        NavigationLink(value: EntryRoute(result.entry)) {
                            RecentEntryRow(entry: result.entry, photoURL: photoURL(result.entry), videoURL: videoURL(result.entry))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        case .failed:
            if usedCloud {
                message("Claude couldn't answer right now.", detail: "Check your connection, or switch back to on device.")
            } else {
                message("Search isn't available right now.", detail: "Apple Intelligence may be off or still getting ready.")
            }
        }
    }

    private func message(_ title: String, detail: String) -> some View {
        VStack(spacing: Spacing.xs) {
            Text(title)
                .font(.dsTitle)
                .foregroundStyle(Palette.ink)
            Text(detail)
                .font(.dsMeta)
                .foregroundStyle(Palette.secondaryInk)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xl)
    }
}
