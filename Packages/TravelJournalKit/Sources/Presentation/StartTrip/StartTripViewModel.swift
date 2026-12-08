import Domain
import Foundation
import Observation

@MainActor @Observable
final class StartTripViewModel {
    private let dependencies: AppDependencies

    var name = ""
    private(set) var isStarting = false
    private(set) var failed = false

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    var canStart: Bool {
        !isStarting && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The current city; never overwrites what the user typed meanwhile. Empty when the location is unknown.
    func suggestName() async {
        guard name.isEmpty, let placeName = await dependencies.context.currentContext().placeName else { return }
        if name.isEmpty {
            name = placeName.components(separatedBy: ",").first ?? placeName
        }
    }

    func start() async -> Trip? {
        guard canStart else { return nil }
        isStarting = true
        failed = false
        defer { isStarting = false }
        do {
            return try await dependencies.tripLifecycle.start(named: name)
        } catch {
            failed = true
            return nil
        }
    }
}
