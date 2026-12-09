import Foundation

/// A trip's recap, laid over the user's own timeline: a title and one sentence, a name for each day, short names for
/// memories that belong together, and a few starred memories. It adds structure around the user's words and never retells them.
/// Stored with the IDs of the entries it was written from: it opens instantly, and only a new entry makes it outdated.
public struct TripStory: Sendable, Equatable {
    public let tripID: UUID
    public let title: String
    /// One sentence about the trip as a whole.
    public let summary: String
    public let dayNames: [DayName]
    public let moments: [Moment]
    /// Starred entries, in trip order.
    public let highlights: [UUID]
    public let writer: Writer
    /// The entries the story was written from.
    public let entryIDs: Set<UUID>
    public let createdAt: Date

    public init(
        tripID: UUID,
        title: String,
        summary: String = "",
        dayNames: [DayName] = [],
        moments: [Moment] = [],
        highlights: [UUID],
        writer: Writer,
        entryIDs: Set<UUID>,
        createdAt: Date
    ) {
        self.tripID = tripID
        self.title = title
        self.summary = summary
        self.dayNames = dayNames
        self.moments = moments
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

    /// Consecutive memories of one day that belong together, named in a few words, e.g. "Figure shopping".
    public struct Moment: Sendable, Equatable {
        public let entryIDs: [UUID]
        public let name: String

        public init(entryIDs: [UUID], name: String) {
            self.entryIDs = entryIDs
            self.name = name
        }
    }

    /// Where the story was written, so the screen can say whether anything left the phone.
    public enum Writer: String, Sendable, Equatable {
        case onDevice
        case privateCloudCompute
        /// Anthropic's Claude, through its API.
        case claude
    }

    /// What a writer returns; the service checks it against the entries and adds what only it knows.
    public struct Draft: Sendable, Equatable {
        public let title: String
        public let summary: String
        public let dayNames: [DayName]
        public let moments: [Moment]
        public let highlights: [UUID]

        public init(title: String, summary: String = "", dayNames: [DayName] = [], moments: [Moment] = [], highlights: [UUID]) {
            self.title = title
            self.summary = summary
            self.dayNames = dayNames
            self.moments = moments
            self.highlights = highlights
        }
    }

    /// Written before recaps had a sentence and moment names: offered for an update like an outdated one.
    public var isEarlierFormat: Bool {
        summary.isEmpty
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
