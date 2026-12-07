import DesignSystem
import Domain
import SwiftUI

/// Chooses between starting a trip and capturing into the ongoing one, and owns the trip-level actions.
struct CaptureView: View {
    private let dependencies: AppDependencies
    @State private var viewModel: CaptureViewModel
    @State private var isConfirmingEnd = false

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        _viewModel = State(initialValue: CaptureViewModel(dependencies: dependencies))
    }

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .dsScreenBackground()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: EntryRoute.self) { route in
                    EntryDetailView(route: route, dependencies: dependencies)
                }
                .confirmationDialog(
                    "End \(viewModel.ongoingTrip?.name ?? "this trip")?",
                    isPresented: $isConfirmingEnd,
                    titleVisibility: .visible
                ) {
                    Button("End trip", role: .destructive) {
                        Task { await viewModel.endOngoingTrip() }
                    }
                } message: {
                    Text("Its memories stay in Trips. New memories will need a new trip.")
                }
        }
        .task { await viewModel.observeAvailability() }
        .task { await viewModel.observeTrips() }
        .task(id: viewModel.ongoingTrip?.id) { await viewModel.observeRecentEntries() }
    }

    @ViewBuilder
    private var content: some View {
        if !viewModel.hasLoadedTrips {
            ProgressView()
        } else if let trip = viewModel.ongoingTrip {
            NoteComposerView(viewModel: viewModel, trip: trip, onEndTrip: { isConfirmingEnd = true })
        } else {
            StartTripView(viewModel: viewModel)
        }
    }
}

#Preview("Ongoing trip") {
    CaptureView(dependencies: .preview())
}

#Preview("No trip") {
    CaptureView(dependencies: .preview(trips: []))
}

#Preview("Smart tags off") {
    CaptureView(dependencies: .preview(availability: .unavailable(reason: .notEnabled)))
}
