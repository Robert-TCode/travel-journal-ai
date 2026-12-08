import DesignSystem
import Domain
import Foundation
import Observation

@MainActor @Observable
final class TripViewModel {
    private let dependencies: AppDependencies

    /// Follows the stored trip, so a rename or the trip ending shows at once.
    private(set) var trip: Trip
    private(set) var entries: [Entry] = []
    private(set) var hasLoadedEntries = false
    private(set) var availability: AIModelAvailability?

    private(set) var story: TripStory?
    /// False when memories were added after the recap was made: it is still shown, with an offer to update it.
    private(set) var storyIsCurrent = false
    private(set) var isWritingStory = false
    private(set) var storyFailure: TripStoryError?
    /// Settable so their alerts can dismiss them.
    var renameFailed = false
    var endFailed = false

    init(trip: Trip, dependencies: AppDependencies) {
        self.trip = trip
        self.dependencies = dependencies
    }

    var writer: TripStory.Writer { dependencies.stories.writerKind }

    var sky: Sky { Sky.dominant(in: entries) }

    /// Distinct places in trip order, city part only: "Kyoto · Osaka".
    var places: [String] {
        var seen = Set<String>()
        return entries
            .compactMap(\.city)
            .filter { seen.insert($0).inserted }
    }

    struct Day: Identifiable {
        let number: Int
        let date: Date
        let moments: [TimelineMoment]
        let sky: Sky
        let isToday: Bool
        /// The first city of the day; rows leave it out, the header already says it.
        let place: String?
        /// The recap's name for the day, else its place.
        let detail: String?
        var id: Date { date }
    }

    func days(now: Date = .now, calendar: Calendar = .current) -> [Day] {
        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.createdAt) }
        return grouped.keys.sorted().map { date in
            let dayEntries = grouped[date] ?? []
            let number = trip.dayNumber(of: date, calendar: calendar)
            let isToday = calendar.isDate(date, inSameDayAs: now)
            let when = isToday ? "Today" : date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
            let place = dayEntries.compactMap(\.city).first
            let what = story?.name(ofDay: number) ?? place
            return Day(
                number: number,
                date: date,
                moments: TimelineMoment.moments(of: dayEntries),
                sky: Sky.dominant(in: dayEntries, calendar: calendar),
                isToday: isToday,
                place: place,
                detail: [when, what].compactMap { $0 }.joined(separator: " · ")
            )
        }
    }

    var highlightCaptions: [UUID: String] {
        Dictionary((story?.highlights ?? []).map { ($0.entryID, $0.caption) }, uniquingKeysWith: { first, _ in first })
    }

    /// The stored entry, or while it is being indexed, the same entry with the tags generated so far.
    func displayed(_ entry: Entry) -> Entry {
        dependencies.liveIndexing.preview(of: entry) ?? entry
    }

    func photoURLs(of entry: Entry) -> [URL] {
        entry.photoNames.map(dependencies.media.photoURL(named:))
    }

    func videoURL(of entry: Entry) -> URL? {
        entry.videoName.map(dependencies.media.videoURL(named:))
    }

    func observeTrip() async {
        for await trips in await dependencies.trips.tripUpdates() {
            if let stored = trips.first(where: { $0.id == trip.id }) {
                trip = stored
            }
        }
    }

    func observeEntries() async {
        for await entries in await dependencies.entries.entryUpdates(tripID: trip.id) {
            self.entries = entries.sorted { $0.createdAt < $1.createdAt }
            hasLoadedEntries = true
            await loadStoredStory()
        }
    }

    func observeAvailability() async {
        for await availability in dependencies.availability.availabilityUpdates() {
            self.availability = availability
        }
    }

    func rename(to name: String) async {
        renameFailed = false
        do {
            trip = try await dependencies.tripLifecycle.rename(trip, to: name)
        } catch TripLifecycleError.emptyName {
            // Clearing the field and confirming keeps the old name rather than failing loudly.
        } catch {
            renameFailed = true
        }
    }

    /// True once the trip has ended.
    func endTrip() async -> Bool {
        do {
            try await dependencies.tripLifecycle.end(trip)
            return true
        } catch {
            endFailed = true
            return false
        }
    }

    /// Never runs on its own: only the user's tap spends a model call.
    func makeRecap() async {
        guard !isWritingStory, !entries.isEmpty else { return }
        isWritingStory = true
        storyFailure = nil
        defer { isWritingStory = false }
        do {
            let written = try await dependencies.stories.writeStory(for: trip, entries: entries)
            story = written
            // A memory may have arrived while the model wrote; compare with what is there now.
            storyIsCurrent = written.covers(entries)
        } catch {
            storyFailure = error as? TripStoryError ?? .unexpected
        }
    }

    private func loadStoredStory() async {
        guard !isWritingStory, let stored = await dependencies.stories.storedStory(for: trip, entries: entries) else { return }
        story = stored.story
        storyIsCurrent = stored.isCurrent
    }
}

extension Entry {
    /// The city part of the place name: "Hakone" from "Hakone, Kanagawa".
    var city: String? {
        placeName?.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces)
    }
}
