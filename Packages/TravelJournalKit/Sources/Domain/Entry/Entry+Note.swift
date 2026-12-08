import Foundation

extension Entry {
    /// Whether the writer said anything, typed or spoken. Mood is the writer's feeling, so without words
    /// there is none to find: in the photo eval the model read "relaxed" into every garden photo.
    public var hasWrittenNote: Bool {
        [text, transcript ?? ""].contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// What is said in the video, when anything was.
    public var spokenInVideo: String? {
        videoTranscript.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Photos or a video: something the model can look at.
    public var hasVisuals: Bool {
        !photoNames.isEmpty || videoName != nil
    }
}

extension Entry {
    /// Indexing starts over so tags and search learn the new words; the old tags stay until it finishes.
    public func replacingNote(with text: String) -> Entry {
        var entry = self
        entry.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.indexingStatus = .pending
        entry.indexingFailure = nil
        return entry
    }
}
