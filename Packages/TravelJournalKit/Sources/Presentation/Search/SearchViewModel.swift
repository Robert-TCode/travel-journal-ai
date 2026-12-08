import Domain
import Foundation
import Observation

/// Search across every trip. Opened from inside a trip, that trip's results come first.
@MainActor @Observable
final class SearchViewModel {
    private let dependencies: AppDependencies
    let currentTripID: UUID?
    private var trips: [Trip] = []
    private(set) var entries: [Entry] = []

    var query = ""
    private(set) var state = State.idle
    /// Which model the shown results came from, captured when the search ran.
    private(set) var searchedWithCloud = false
    private var searchedIDs: [UUID] = []
    /// Bumped by every submit and clear, so only the latest search may change what the screen shows.
    private var generation = 0

    enum State: Equatable {
        case idle
        case searching
        /// Empty means the journal has nothing that answers the question.
        case results([SearchResult])
        case failed
    }

    init(dependencies: AppDependencies, currentTripID: UUID? = nil) {
        self.dependencies = dependencies
        self.currentTripID = currentTripID
    }

    func observeTrips() async {
        for await trips in await dependencies.trips.tripUpdates() {
            self.trips = trips
            refreshResults()
        }
    }

    func observeEntries() async {
        for await entries in await dependencies.entries.allEntryUpdates() {
            self.entries = entries
            refreshResults()
        }
    }

    /// Runs on submit, not on every keystroke: each search is two model calls.
    func submit() async {
        let question = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return clear() }
        generation += 1
        let current = generation
        state = .searching
        searchedWithCloud = dependencies.cloudSwitch.usesCloud
        do {
            let ids = try await dependencies.searcher.search(question)
            // A newer submit or a clear happened while the model worked: its answer wins.
            guard current == generation else { return }
            searchedIDs = ids
            state = .results(results(for: ids))
        } catch {
            guard current == generation else { return }
            state = .failed
        }
    }

    func clear() {
        generation += 1
        query = ""
        searchedIDs = []
        state = .idle
    }

    func photoURL(for entry: Entry) -> URL? {
        entry.photoNames.first.map(dependencies.media.photoURL(named:))
    }

    func videoURL(for entry: Entry) -> URL? {
        entry.videoName.map(dependencies.media.videoURL(named:))
    }

    private func results(for ids: [UUID]) -> [SearchResult] {
        SearchResult.prioritizing(SearchResult.results(for: ids, entries: entries, trips: trips), tripID: currentTripID)
    }

    /// Shown results follow edits to their entries, e.g. tags that finish indexing.
    private func refreshResults() {
        if case .results = state {
            state = .results(results(for: searchedIDs))
        }
    }
}
