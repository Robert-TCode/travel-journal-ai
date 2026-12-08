import Foundation

/// A trip's recap, laid over the user's own timeline: the model adds around their words and photos, never rewrites them.
/// Stored with the IDs of the entries it was written from: it opens instantly, and only a new entry makes it outdated.
public struct TripStory: Sendable, Equatable {
    public let tripID: UUID
    public let title: String
    public let text: String
    public let dayNames: [DayName]
    public let highlights: [Highlight]
    public let writer: Writer
    /// The entries the story was written from.
    public let entryIDs: Set<UUID>
    public let createdAt: Date

    public init(
        tripID: UUID,
        title: String,
        text: String,
        dayNames: [DayName] = [],
        highlights: [Highlight],
        writer: Writer,
        entryIDs: Set<UUID>,
        createdAt: Date
    ) {
        self.tripID = tripID
        self.title = title
        self.text = text
        self.dayNames = dayNames
        self.highlights = highlights
        self.writer = writer
        self.entryIDs = entryIDs
        self.createdAt = createdAt
    }

    /// A short name for one day of the trip, e.g. "Steam and black eggs". `day` counts from 1, as `Trip.dayNumber(of:)` does.
    public struct DayName: Sendable, Equatable {
        public let day: Int
        public let name: String

        public init(day: Int, name: String) {
            self.day = day
            self.name = name
        }
    }

    /// An entry worth showing, in the model's words. The card itself shows the entry as stored.
    public struct Highlight: Sendable, Equatable {
        public let entryID: UUID
        public let caption: String

        public init(entryID: UUID, caption: String) {
            self.entryID = entryID
            self.caption = caption
        }
    }

    /// Where the story was written, so the screen can say whether anything left the phone.
    public enum Writer: String, Sendable, Equatable {
        case onDevice
        case privateCloudCompute
        /// Anthropic's Claude, through its API.
        case claude
    }

    /// What a writer returns; the service adds what only it knows.
    public struct Draft: Sendable, Equatable {
        public let title: String
        public let text: String
        public let dayNames: [DayName]
        public let highlights: [Highlight]

        public init(title: String, text: String, dayNames: [DayName] = [], highlights: [Highlight]) {
            self.title = title
            self.text = text
            self.dayNames = dayNames
            self.highlights = highlights
        }
    }

    public func name(ofDay day: Int) -> String? {
        dayNames.first { $0.day == day }?.name
    }

    /// True while the trip has no entry the story doesn't know. Edits to known entries, such as tags that arrive after
    /// indexing, don't count: rewriting a story costs a cloud call, and a new tag rarely changes the story.
    public func covers(_ entries: [Entry]) -> Bool {
        entries.allSatisfy { entryIDs.contains($0.id) }
    }
}
