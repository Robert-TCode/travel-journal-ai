import Foundation

/// Opens a trip's story instantly when one exists, and writes one only when asked and only when it would be new:
/// writing costs a model call (with Claude, real tokens), so it never happens on its own, and never twice for the
/// same entries.
public struct TripStoryService: Sendable {
    private let writer: any TripStoryWriter
    private let repository: any TripStoryRepository
    private let now: @Sendable () -> Date

    public init(writer: any TripStoryWriter, repository: any TripStoryRepository, now: @escaping @Sendable () -> Date = { .now }) {
        self.writer = writer
        self.repository = repository
        self.now = now
    }

    public var writerKind: TripStory.Writer { writer.writer }

    public func deleteStory(forTrip tripID: UUID) async throws {
        try await repository.delete(forTrip: tripID)
    }

    /// The stored story, and whether it still covers every entry. An outdated story is still shown, marked as such.
    public func storedStory(for trip: Trip, entries: [Entry]) async -> (story: TripStory, isCurrent: Bool)? {
        guard let story = try? await repository.story(forTrip: trip.id) else { return nil }
        return (story, story.covers(entries) && !story.isEarlierFormat)
    }

    /// Returns the stored story without calling the model when it already covers every entry, whoever asks:
    /// only a new entry is worth a new story.
    public func writeStory(for trip: Trip, entries: [Entry]) async throws -> TripStory {
        let ordered = entries.sorted { $0.createdAt < $1.createdAt }
        guard !ordered.isEmpty else { throw TripStoryError.noEntries }
        if let stored = try? await repository.story(forTrip: trip.id), stored.covers(ordered), !stored.isEarlierFormat {
            return stored
        }
        let draft = try await writer.write(trip: trip, entries: ordered)
        let known = Set(ordered.map(\.id))
        let days = Set(ordered.map { trip.dayNumber(of: $0.createdAt) })
        var seen = Set<UUID>()
        var namedDays = Set<Int>()
        let story = TripStory(
            tripID: trip.id,
            title: draft.title,
            summary: draft.summary,
            // A name for a day without memories would label nothing; one per day.
            dayNames: draft.dayNames.filter { days.contains($0.day) && namedDays.insert($0.day).inserted },
            moments: Self.validMoments(draft.moments, in: ordered, trip: trip),
            // A highlight must open a real entry; anything else is dropped rather than shown broken.
            highlights: draft.highlights.filter { known.contains($0) && seen.insert($0).inserted },
            writer: writer.writer,
            entryIDs: Set(ordered.map(\.id)),
            createdAt: now()
        )
        try? await repository.save(story)
        return story
    }

    /// A moment must be what the timeline can show as one stack: two or more entries that follow each other within one
    /// day, each in at most one moment. The model only sees labels, so anything else is dropped, not repaired.
    static func validMoments(_ moments: [TripStory.Moment], in ordered: [Entry], trip: Trip) -> [TripStory.Moment] {
        let position = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1.id, $0) })
        var used = Set<UUID>()
        return moments.compactMap { moment in
            let indices = Set(moment.entryIDs.compactMap { position[$0] }).sorted()
            guard indices.count >= 2, indices.count == Set(moment.entryIDs).count,
                  let first = indices.first, let last = indices.last, last - first == indices.count - 1,
                  Set(indices.map { trip.dayNumber(of: ordered[$0].createdAt) }).count == 1
            else { return nil }
            let ids = indices.map { ordered[$0].id }
            guard used.isDisjoint(with: ids) else { return nil }
            used.formUnion(ids)
            let name = moment.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? nil : TripStory.Moment(entryIDs: ids, name: name)
        }
    }
}
