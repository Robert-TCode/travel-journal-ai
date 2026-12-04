import DesignSystem
import Domain
import Foundation
import Observation

@MainActor @Observable
final class EntryDetailViewModel {
    let route: EntryRoute
    private let dependencies: AppDependencies

    /// Follows the stored entry, so tags that finish indexing while the screen is open appear.
    private(set) var entry: Entry?

    init(route: EntryRoute, dependencies: AppDependencies) {
        self.route = route
        self.dependencies = dependencies
    }

    func observeEntry() async {
        for await entries in await dependencies.entries.entryUpdates(tripID: route.tripID) {
            entry = entries.first { $0.id == route.entryID }
        }
    }

    func photoURLs(of entry: Entry) -> [URL] {
        entry.photoNames.map(dependencies.media.photoURL(named:))
    }

    func videoURL(of entry: Entry) -> URL? {
        entry.videoName.map(dependencies.media.videoURL(named:))
    }

    /// Mood is stored as one of the tags; it's shown apart so it doesn't read like a topic.
    func mood(of entry: Entry) -> String? {
        entry.tags.first { Mood(rawValue: $0) != nil }
    }

    func topics(of entry: Entry) -> [String] {
        entry.tags.filter { Mood(rawValue: $0) == nil }
    }

    /// "Owakudani · Hakone, Kanagawa".
    func place(of entry: Entry) -> String? {
        let parts = [entry.landmark, entry.placeName].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
