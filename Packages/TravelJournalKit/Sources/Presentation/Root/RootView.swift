import SwiftUI
import Foundation
import Domain
import DesignSystem

/// One stack: Trips at the root, a trip above it, a memory above that.
public struct RootView: View {
    private let dependencies: AppDependencies
    /// Untyped: trips and memories both go on it.
    @State private var path = NavigationPath()
    @State private var hasRouted = false

    public init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    public var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-designCatalog") {
            DesignSystemCatalog()
        } else {
            stack
        }
        #else
        stack
        #endif
    }

    private var stack: some View {
        NavigationStack(path: $path) {
            TripsView(dependencies: dependencies, onOpen: { path.append(TripRoute(trip: $0)) })
                .navigationDestination(for: TripRoute.self) { route in
                    TripView(trip: route.trip, dependencies: dependencies)
                }
                .navigationDestination(for: EntryRoute.self) { route in
                    EntryDetailView(route: route, dependencies: dependencies)
                }
                .navigationDestination(for: MomentRoute.self) { route in
                    MomentCarouselView(route: route, dependencies: dependencies)
                }
        }
        .tint(Palette.accent)
        .environment(dependencies.liveIndexing)
        // Hidden until the first list of trips arrives, so an ongoing trip opens without Trips flashing first.
        .opacity(hasRouted ? 1 : 0)
        .background(Palette.background.ignoresSafeArea())
        .task { await routeAtLaunch() }
    }

    private func routeAtLaunch() async {
        guard !hasRouted else { return }
        for await trips in await dependencies.trips.tripUpdates() {
            var instantly = Transaction()
            instantly.disablesAnimations = true
            withTransaction(instantly) { path = NavigationPath(LaunchRoute.initialPath(for: trips)) }
            break
        }
        hasRouted = true
    }
}

#Preview {
    RootView(dependencies: .preview())
}
