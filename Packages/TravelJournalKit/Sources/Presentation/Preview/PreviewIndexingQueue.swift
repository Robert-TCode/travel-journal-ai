import Domain

struct PreviewIndexingQueue: IndexingQueue {
    func enqueue(_ entry: Entry) async {}
    func reindex(_ entry: Entry) async {}
}
