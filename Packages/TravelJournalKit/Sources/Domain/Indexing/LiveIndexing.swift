import Foundation
import Observation

/// What the model is writing right now, for screens that stay open while an entry is indexed.
/// Kept in memory on purpose: a half-generated tag must never reach the store, and the stored entry
/// is written once, when indexing finishes.
@MainActor @Observable
public final class LiveIndexing {
    private var partials: [UUID: EntryIndex] = [:]
    private var indexing: Set<UUID> = []

    nonisolated public init() {}

    /// The entry as it will look with the tags generated so far, while it is still pending.
    public func preview(of entry: Entry) -> Entry? {
        guard entry.indexingStatus == .pending, let partial = partials[entry.id] else { return nil }
        // Applied to the entry as stored now, so a note added while the model works shows at once.
        return entry.previewing(partial)
    }

    /// True only while the entry is actually being transcribed or tagged. A pending entry that isn't waits for
    /// another launch, or for the model to be ready, so "tagging" would be a promise the screen can't keep.
    public func isIndexing(_ entry: Entry) -> Bool {
        entry.indexingStatus == .pending && indexing.contains(entry.id)
    }

    func begin(_ id: UUID) {
        indexing.insert(id)
    }

    func show(_ partial: EntryIndex, for id: UUID) {
        partials[id] = partial
    }

    func clear(_ id: UUID) {
        partials[id] = nil
        indexing.remove(id)
    }
}
