import DesignSystem
import Domain
import Foundation
import SwiftUI

struct TripsView: View {
    @State private var viewModel: TripsViewModel
    private let dependencies: AppDependencies
    private let onOpen: (Trip) -> Void
    @State private var isStartingTrip = false
    @State private var isSearching = false
    @State private var tripToDelete: Trip?

    init(dependencies: AppDependencies, onOpen: @escaping (Trip) -> Void) {
        self.dependencies = dependencies
        _viewModel = State(initialValue: TripsViewModel(dependencies: dependencies))
        self.onOpen = onOpen
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .dsScreenBackground()
            // The back button on a trip reads "All trips".
            .navigationTitle("All trips")
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                if viewModel.canStartTrip && !viewModel.summaries.isEmpty {
                    // A band in the page's color, like the capture dock's, so cards scrolling past never show
                    // around the button.
                    startButton
                        .padding(.horizontal, Spacing.l)
                        .padding(.vertical, Spacing.s)
                        .background(Palette.background.ignoresSafeArea(edges: .bottom))
                }
            }
            .sheet(isPresented: $isStartingTrip) {
                StartTripSheet(dependencies: dependencies, onStarted: onOpen)
            }
            .confirmationDialog(
                tripToDelete.map { "Delete \($0.name)?" } ?? "",
                isPresented: Binding(get: { tripToDelete != nil }, set: { if !$0 { tripToDelete = nil } }),
                titleVisibility: .visible,
                presenting: tripToDelete
            ) { trip in
                Button("Delete trip", role: .destructive) {
                    Task { await viewModel.delete(trip) }
                }
            } message: { _ in
                Text("Its memories, photos, videos and voice notes are deleted too. Copies in your photo library stay.")
            }
            .alert("Couldn't delete the trip. Try again.", isPresented: $viewModel.deletionFailed) {
                Button("OK", role: .cancel) {}
            }
            .sheet(isPresented: $isSearching) {
                SearchSheet(dependencies: dependencies)
            }
            .task { await viewModel.observeTrips() }
            .task { await viewModel.observeEntries() }
    }

    @ViewBuilder
    private var content: some View {
        if !viewModel.hasLoaded {
            ProgressView()
        } else if viewModel.summaries.isEmpty {
            EmptyStateView(
                systemImage: "suitcase.rolling",
                title: "No trips yet",
                message: "Start a trip, then capture notes, photos and voice notes as you go."
            ) {
                startButton
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.m) {
                    header
                    ForEach(viewModel.summaries) { summary in
                        NavigationLink(value: TripRoute(trip: summary.trip)) {
                            TripCard(summary: summary, sky: viewModel.skies[summary.id] ?? .unknown)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Delete trip", systemImage: "trash", role: .destructive) {
                                tripToDelete = summary.trip
                            }
                        }
                    }
                }
                .padding(Spacing.l)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text("Trips")
                .font(.dsDisplay)
                .foregroundStyle(Palette.ink)
            Spacer()
            #if DEBUG
            if dependencies.cloudSwitch.isAvailable {
                ModelSwitchMenu(cloudSwitch: dependencies.cloudSwitch)
            }
            #endif
            Button("Search", systemImage: "magnifyingglass") { isSearching = true }
                .buttonStyle(.dsIconAction)
        }
        .padding(.bottom, Spacing.xs)
    }

    private var startButton: some View {
        Button { isStartingTrip = true } label: {
            Text("Start a trip").frame(maxWidth: .infinity)
        }
        .buttonStyle(.dsPrimary)
    }
}

#Preview("Trips") {
    NavigationStack {
        TripsView(dependencies: .preview(), onOpen: { _ in })
    }
}

#Preview("No trips") {
    NavigationStack {
        TripsView(dependencies: .preview(trips: []), onOpen: { _ in })
    }
}
