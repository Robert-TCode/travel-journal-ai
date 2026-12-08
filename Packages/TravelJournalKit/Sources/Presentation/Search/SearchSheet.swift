import DesignSystem
import Domain
import SwiftUI

/// Search over all trips, in a sheet: closing it returns to wherever it was opened.
/// A result opens inside the sheet, so the screen underneath never changes.
struct SearchSheet: View {
    private let dependencies: AppDependencies
    @State private var viewModel: SearchViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFieldFocused: Bool

    init(dependencies: AppDependencies, currentTripID: UUID? = nil) {
        self.dependencies = dependencies
        _viewModel = State(initialValue: SearchViewModel(dependencies: dependencies, currentTripID: currentTripID))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    SearchField(
                        text: $viewModel.query,
                        onSubmit: { Task { await viewModel.submit() } },
                        onClear: viewModel.clear
                    )
                    .focused($isFieldFocused)
                    if viewModel.searchedWithCloud && viewModel.state != .idle {
                        StatusLabel("Searched with Claude", systemImage: "cloud")
                    }
                    SearchResultsView(
                        state: viewModel.state,
                        usedCloud: viewModel.searchedWithCloud,
                        photoURL: viewModel.photoURL(for:),
                        videoURL: viewModel.videoURL(for:)
                    )
                }
                .padding(Spacing.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .dsScreenBackground()
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .navigationDestination(for: EntryRoute.self) { route in
                EntryDetailView(route: route, dependencies: dependencies)
            }
        }
        .environment(dependencies.liveIndexing)
        .task { await viewModel.observeTrips() }
        .task { await viewModel.observeEntries() }
        .onAppear { isFieldFocused = true }
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        SearchSheet(dependencies: .preview())
    }
}
