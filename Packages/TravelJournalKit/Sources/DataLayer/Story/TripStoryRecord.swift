import Domain
import Foundation
import SwiftData

/// Day names and moments are stored as parallel arrays: SwiftData stores arrays of strings natively, and they stay readable.
/// A moment's entries are one string of IDs joined by commas.
@Model
final class TripStoryRecord {
    @Attribute(.unique) var tripID: UUID
    var title: String
    var summary: String = ""
    var highlightEntryIDs: [String] = []
    var dayNumbers: [Int] = []
    var dayNames: [String] = []
    var momentEntryIDs: [String] = []
    var momentNames: [String] = []
    var writer: String
    var entryIDs: [String] = []
    var createdAt: Date

    init(_ story: TripStory) {
        tripID = story.tripID
        title = ""
        writer = ""
        createdAt = story.createdAt
        update(from: story)
    }

    func update(from story: TripStory) {
        title = story.title
        summary = story.summary
        highlightEntryIDs = story.highlights.map(\.uuidString)
        dayNumbers = story.dayNames.map(\.day)
        dayNames = story.dayNames.map(\.name)
        momentEntryIDs = story.moments.map { $0.entryIDs.map(\.uuidString).joined(separator: ",") }
        momentNames = story.moments.map(\.name)
        writer = story.writer.rawValue
        entryIDs = story.entryIDs.map(\.uuidString).sorted()
        createdAt = story.createdAt
    }

    var story: TripStory {
        TripStory(
            tripID: tripID,
            title: title,
            summary: summary,
            dayNames: zip(dayNumbers, dayNames).map { TripStory.DayName(day: $0, name: $1) },
            moments: zip(momentEntryIDs, momentNames).map { ids, name in
                TripStory.Moment(entryIDs: ids.split(separator: ",").compactMap { UUID(uuidString: String($0)) }, name: name)
            },
            highlights: highlightEntryIDs.compactMap(UUID.init(uuidString:)),
            writer: TripStory.Writer(rawValue: writer) ?? .onDevice,
            entryIDs: Set(entryIDs.compactMap(UUID.init(uuidString:))),
            createdAt: createdAt
        )
    }
}

@ModelActor
public actor SwiftDataTripStoryRepository: TripStoryRepository {

    public func story(forTrip tripID: UUID) throws -> TripStory? {
        try record(forTrip: tripID)?.story
    }

    public func save(_ story: TripStory) throws {
        if let record = try record(forTrip: story.tripID) {
            record.update(from: story)
        } else {
            modelContext.insert(TripStoryRecord(story))
        }
        try modelContext.save()
    }

    public func delete(forTrip tripID: UUID) throws {
        guard let record = try record(forTrip: tripID) else { return }
        modelContext.delete(record)
        try modelContext.save()
    }

    private func record(forTrip tripID: UUID) throws -> TripStoryRecord? {
        var descriptor = FetchDescriptor<TripStoryRecord>(predicate: #Predicate { $0.tripID == tripID })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }
}
