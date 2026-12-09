#if DEBUG
import DataLayer
import Domain
import Foundation
import OSLog

/// Adds the trips in Documents/Demo/journal.json, for the README's screenshots. Launched with `-demoJournal`
/// by Demo/run-device.sh. Entries are saved pending with their own date, place and weather, then indexed by the real
/// model like any capture: only what the user would have captured is scripted, never what the model adds.
struct DemoJournalLoader {
    struct Journal: Decodable {
        let trips: [DemoTrip]
    }

    struct DemoTrip: Decodable {
        let name: String
        let start: Date
        /// Nil keeps the trip ongoing.
        let end: Date?
        /// Moves the trip by whole days so its last entry falls on today: an ongoing trip opens on today's page.
        let endsToday: Bool?
        let entries: [DemoEntry]
    }

    struct DemoEntry: Decodable {
        let at: Date
        let latitude: Double?
        let longitude: Double?
        let weather: String?
        let dayPhase: String?
        let text: String?
        let photos: [String]?
        let voice: String?
        let video: String?
    }

    static let folder = URL.documentsDirectory.appending(path: "Demo")

    let entries: any EntryRepository
    let trips: any TripRepository
    let media: any MediaStore
    let places: DeviceEntryContextProvider
    private let logger = Logger(subsystem: "TravelJournal", category: "demo")

    /// Adds the demo trips next to whatever the journal holds. A trip whose name is already there is skipped, so a
    /// second launch with `-demoJournal` adds nothing, and an ongoing demo trip is skipped while another is ongoing.
    func loadMissingTrips() async {
        var existing: [Trip] = []
        for await current in await trips.tripUpdates() {
            existing = current
            break
        }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let journal = try decoder.decode(Journal.self, from: Data(contentsOf: Self.folder.appending(path: "journal.json")))
            var hasOngoingTrip = existing.contains(where: \.isOngoing)
            var loaded = 0
            for trip in journal.trips where !existing.contains(where: { $0.name == trip.name }) {
                if trip.end == nil {
                    guard !hasOngoingTrip else {
                        logger.error("demo trip \(trip.name) not loaded: another trip is ongoing")
                        continue
                    }
                    hasOngoingTrip = true
                }
                try await load(trip)
                loaded += 1
            }
            logger.info("demo journal: \(loaded) of \(journal.trips.count) trips loaded")
        } catch {
            logger.error("demo journal not loaded: \(error)")
        }
    }

    private func load(_ demo: DemoTrip) async throws {
        let shift = demo.endsToday == true ? Self.daysToToday(from: demo.entries.map(\.at).max() ?? demo.start) : 0
        let trip = Trip(name: demo.name, startedAt: demo.start.addingTimeInterval(shift), endedAt: demo.end?.addingTimeInterval(shift))
        try await trips.save(trip)
        for item in demo.entries {
            try await entries.save(await entry(from: item, in: trip, shiftedBy: shift))
        }
    }

    private func entry(from item: DemoEntry, in trip: Trip, shiftedBy shift: TimeInterval) async throws -> Entry {
        var photoNames: [String] = []
        for photo in item.photos ?? [] {
            photoNames.append(try await media.storePhoto(Data(contentsOf: Self.folder.appending(path: photo))))
        }
        let audioName = if let voice = item.voice { try await media.storeAudio(copyingFrom: Self.folder.appending(path: voice)) } else { String?.none }
        let videoName = if let video = item.video { try await media.storeVideo(copyingFrom: Self.folder.appending(path: video)) } else { String?.none }
        let entry = Entry(
            tripID: trip.id,
            text: item.text ?? "",
            photoNames: photoNames,
            audioName: audioName,
            videoName: videoName,
            createdAt: item.at.addingTimeInterval(shift),
            weather: item.weather.flatMap(WeatherCondition.init(rawValue:)),
            dayPhase: item.dayPhase.flatMap(DayPhase.init(rawValue:))
        )
        guard let latitude = item.latitude, let longitude = item.longitude else { return entry }
        return entry.applying(await places.placeContext(at: Coordinate(latitude: latitude, longitude: longitude)))
    }

    private static func daysToToday(from date: Date) -> TimeInterval {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: .now)).day ?? 0
        return TimeInterval(days) * 86_400
    }
}
#endif
