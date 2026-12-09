import Domain
import Foundation
import SwiftData

/// Highlights and day names are each stored as two parallel arrays: SwiftData stores arrays of strings natively, and the pair stays readable.
@Model
final class TripStoryRecord {
    @Attribute(.unique) var tripID: UUID
    var title: String
    var text: String
    var highlightEntryIDs: [String] = []
    var highlightCaptions: [String] = []
    var dayNumbers: [Int] = []
    var dayNames: [String] = []
    var writer: String
    var entryIDs: [String] = []
    var createdAt: Date

    init(_ story: TripStory) {
        tripID = story.tripID
        title = ""
        text = ""
        writer = ""
        createdAt = story.createdAt
        update(from: story)
    }

    func update(from story: TripStory) {
        title = story.title
        text = story.text
        highlightEntryIDs = story.highlights.map(\.entryID.uuidString)
        highlightCaptions = story.highlights.map(\.caption)
        dayNumbers = story.dayNames.map(\.day)
        dayNames = story.dayNames.map(\.name)
        writer = story.writer.rawValue
        entryIDs = story.entryIDs.map(\.uuidString).sorted()
        createdAt = story.createdAt
    }

    var story: TripStory {
        TripStory(
            tripID: tripID,
            title: title,
            text: text,
            dayNames: zip(dayNumbers, dayNames).map { TripStory.DayName(day: $0, name: $1) },
            highlights: zip(highlightEntryIDs, highlightCaptions).compactMap { id, caption in
                UUID(uuidString: id).map { TripStory.Highlight(entryID: $0, caption: caption) }
            },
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
