import Domain
import Synchronization

final class MockIndexingQueue: IndexingQueue {
    private let enqueued = Mutex<[Entry]>([])
    private let reindexed = Mutex<[Entry]>([])

    var enqueuedEntries: [Entry] { enqueued.withLock { $0 } }
    var reindexedEntries: [Entry] { reindexed.withLock { $0 } }

    func enqueue(_ entry: Entry) async {
        enqueued.withLock { $0.append(entry) }
    }

    func reindex(_ entry: Entry) async {
        reindexed.withLock { $0.append(entry) }
    }
}
