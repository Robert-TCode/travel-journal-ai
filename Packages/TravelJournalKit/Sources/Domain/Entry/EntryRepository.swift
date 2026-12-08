import Foundation

/// Saving never involves the model, so a memory is never lost to an AI failure.
public protocol EntryRepository: Sendable {
    /// Inserts the entry, or replaces the stored one with the same `id`.
    func save(_ entry: Entry) async throws

    /// The stored entry, or nil if it is gone.
    func entry(withID id: UUID) async throws -> Entry?

    /// Changes the stored entry in one step, so writers that overlap (indexing, a note added to a fresh photo)
    /// never undo each other with an older copy. Does nothing if the entry is gone, so a write that follows
    /// a save can't bring back an entry the user deleted meanwhile. Returns the stored result.
    @discardableResult
    func update(entryID: UUID, _ change: @Sendable (inout Entry) -> Void) async throws -> Entry?

    /// Removes the entry's record; its media files are the caller's to delete.
    func delete(entryID: UUID) async throws

    /// The trip's entries, newest first: the current list right away, then a new list after every change.
    /// Each call returns a new stream, so every screen gets its own.
    func entryUpdates(tripID: UUID) async -> AsyncStream<[Entry]>

    /// Every trip's entries, newest first, with the same delivery as `entryUpdates(tripID:)`.
    func allEntryUpdates() async -> AsyncStream<[Entry]>

    /// Entries whose indexing never finished, oldest first, so they can be resumed after a restart.
    func pendingEntries() async throws -> [Entry]
}
