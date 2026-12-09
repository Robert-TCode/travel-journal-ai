import DesignSystem
import SwiftUI

/// A moment's memories side by side: each page is the memory's own screen, so everything it offers works here too.
struct MomentCarouselView: View {
    let route: MomentRoute
    let dependencies: AppDependencies
    @State private var selection: UUID

    init(route: MomentRoute, dependencies: AppDependencies) {
        self.route = route
        self.dependencies = dependencies
        _selection = State(initialValue: route.selectedID)
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(route.entryIDs, id: \.self) { id in
                EntryDetailView(route: EntryRoute(entryID: id, tripID: route.tripID), dependencies: dependencies)
                    .tag(id)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .dsScreenBackground()
        .navigationTitle(position)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var position: String {
        let index = (route.entryIDs.firstIndex(of: selection) ?? 0) + 1
        return "\(index) of \(route.entryIDs.count)"
    }
}
