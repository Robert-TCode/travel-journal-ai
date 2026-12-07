/// Callers hand off and move on; they never wait for the model.
public protocol IndexingQueue: Sendable {
    /// A new entry: context for the moment of capture is gathered first.
    func enqueue(_ entry: Entry) async
    /// A saved entry with new content: its context is kept, since the moment it was captured has passed.
    func reindex(_ entry: Entry) async
}
