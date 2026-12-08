import Foundation

/// Lives at app level, so indexing outlives the screen that saved the entry.
/// Context is gathered as soon as an entry arrives, so it describes the moment of capture
/// even when the entry waits behind others for the model.
/// Indexing is serial on purpose: the on-device model is a single shared resource, so parallel
/// requests gain no speed and only add memory pressure.
public actor IndexingCoordinator: IndexingQueue {
    private let contextProvider: any EntryContextProvider
    private let transcriber: any Transcriber
    private let indexer: any EntryIndexer
    /// Written only through `update(entryID:)`, one field set at a time: the user may delete an entry while it waits here,
    /// or add a note to it, and indexing must neither bring it back nor write over the note with an older copy.
    private let repository: any EntryRepository
    private let live: LiveIndexing
    /// Each job reads the stored entry when its turn comes, so an entry queued twice would be indexed twice for nothing.
    private var queue: [(entryID: UUID, ready: Task<Void, Never>?)] = []
    private var drainTask: Task<Void, Never>?

    public init(
        contextProvider: any EntryContextProvider,
        transcriber: any Transcriber,
        indexer: any EntryIndexer,
        repository: any EntryRepository,
        live: LiveIndexing
    ) {
        self.contextProvider = contextProvider
        self.transcriber = transcriber
        self.indexer = indexer
        self.repository = repository
        self.live = live
    }

    public func enqueue(_ entry: Entry) {
        append(entry.id, ready: Task { await addContext(to: entry.id) })
    }

    public func reindex(_ entry: Entry) {
        append(entry.id)
    }

    /// Indexes entries left pending by a previous run. Their context is not refetched:
    /// the moment they were captured has passed, and today's location or weather would be wrong.
    public func resumePendingEntries() async {
        let pending = (try? await repository.pendingEntries()) ?? []
        for entry in pending {
            append(entry.id)
        }
    }

    private func append(_ entryID: UUID, ready: Task<Void, Never>? = nil) {
        guard !queue.contains(where: { $0.entryID == entryID }) else { return }
        queue.append((entryID, ready))
        if drainTask == nil {
            drainTask = Task { await drain() }
        }
    }

    /// For tests; the app never needs to wait.
    public func waitUntilIdle() async {
        while let drainTask {
            await drainTask.value
        }
    }

    private func addContext(to entryID: UUID) async {
        let context = await contextProvider.currentContext()
        try? await repository.update(entryID: entryID) { $0 = $0.applying(context) }
    }

    /// Part of the serial step, so a pending voice note or video resumed after a relaunch is transcribed too.
    /// Rethrows only `temporarilyUnavailable`; a recording that can't be transcribed comes back without a transcript.
    private func addTranscripts(to entry: Entry) async throws -> Entry {
        var transcribed = entry
        if let audioName = entry.audioName, entry.transcript == nil {
            transcribed.transcript = try await transcript { try await transcriber.transcribe(audioNamed: audioName) }
        }
        if let videoName = entry.videoName, entry.videoTranscript == nil {
            // Empty rather than nil when it fails, so a re-index doesn't transcribe the same video again.
            transcribed.videoTranscript = try await transcript { try await transcriber.transcribe(videoNamed: videoName) } ?? ""
        }
        if transcribed != entry {
            let transcribed = transcribed
            try? await repository.update(entryID: entry.id) { stored in
                if stored.audioName == transcribed.audioName, stored.transcript == nil {
                    stored.transcript = transcribed.transcript
                }
                if stored.videoName == transcribed.videoName, stored.videoTranscript == nil {
                    stored.videoTranscript = transcribed.videoTranscript
                }
            }
        }
        return transcribed
    }

    private func transcript(_ transcribe: () async throws -> String) async throws -> String? {
        do {
            return try await transcribe()
        } catch IndexingError.temporarilyUnavailable {
            throw IndexingError.temporarilyUnavailable
        } catch {
            return nil
        }
    }

    private func drain() async {
        while !queue.isEmpty {
            let next = queue.removeFirst()
            await next.ready?.value
            await index(next.entryID)
        }
        drainTask = nil
    }

    private func index(_ entryID: UUID) async {
        // Gone means deleted while it waited.
        guard let stored = try? await repository.entry(withID: entryID) else { return }
        await live.begin(entryID)
        await tagAndSave(stored)
        await live.clear(entryID)
    }

    private func tagAndSave(_ stored: Entry) async {
        let entry: Entry
        do {
            entry = try await addTranscripts(to: stored)
        } catch {
            // Left pending, like a busy model: `resumePendingEntries()` tries again on the next launch.
            return
        }
        // Asked about nothing, the model still answers: an untranscribed voice note came back as "japan, tokyo, sakura".
        guard entry.hasWrittenNote || entry.hasVisuals else {
            await finish(entry, with: .failed(.noContent))
            return
        }
        let live = live
        let id = entry.id
        do {
            let index = try await indexer.index(entry) { partial in
                await live.show(partial, for: id)
            }
            await finish(entry, with: .indexed(index))
        } catch IndexingError.temporarilyUnavailable {
            // Left pending: `resumePendingEntries()` tries again on the next launch.
            return
        } catch IndexingError.failed(let failure) {
            await finish(entry, with: .failed(failure))
        } catch {
            await finish(entry, with: .failed(.unexpected))
        }
    }

    private enum Outcome: Sendable {
        case indexed(EntryIndex)
        case failed(IndexingFailure)
    }

    /// If the user added to the memory while the model looked at it, the result describes an older version:
    /// the entry stays pending and the re-index queued with the change finishes it.
    /// If this write fails, the entry simply stays pending.
    private func finish(_ indexed: Entry, with outcome: Outcome) async {
        try? await repository.update(entryID: indexed.id) { stored in
            guard stored.capturedContent == indexed.capturedContent else { return }
            switch outcome {
            case .indexed(let index):
                stored = stored.applying(index)
            case .failed(let failure):
                stored.indexingStatus = .failed
                stored.indexingFailure = failure
            }
        }
    }
}

private extension Entry {
    /// What the user captured, as opposed to what indexing adds to it.
    var capturedContent: (String, [String], String?, String?) {
        (text, photoNames, audioName, videoName)
    }
}
