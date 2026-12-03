import Foundation

/// A trip told as a short story, with highlights that point at the user's own entries.
/// Stored with the IDs of the entries it was written from: it opens instantly, and only a new entry makes it outdated.
public struct TripStory: Sendable, Equatable {
    public let tripID: UUID
    public let title: String
    public let text: String
    public let highlights: [Highlight]
    public let writer: Writer
    /// The entries the story was written from.
    public let entryIDs: Set<UUID>
    public let createdAt: Date

    public init(tripID: UUID, title: String, text: String, highlights: [Highlight], writer: Writer, entryIDs: Set<UUID>, createdAt: Date) {
        self.tripID = tripID
        self.title = title
        self.text = text
        self.highlights = highlights
        self.writer = writer
        self.entryIDs = entryIDs
        self.createdAt = createdAt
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
        public let highlights: [Highlight]

        public init(title: String, text: String, highlights: [Highlight]) {
            self.title = title
            self.text = text
            self.highlights = highlights
        }
    }

    /// True while the trip has no entry the story doesn't know. Edits to known entries, such as tags that arrive after
    /// indexing, don't count: rewriting a story costs a cloud call, and a new tag rarely changes the story.
    public func covers(_ entries: [Entry]) -> Bool {
        entries.allSatisfy { entryIDs.contains($0.id) }
    }
}
