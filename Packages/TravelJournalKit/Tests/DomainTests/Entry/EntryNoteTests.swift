import Foundation
import Testing
import Domain

@Suite("Entry has a written note")
struct EntryNoteTests {
    @Test func typedTextCounts() {
        #expect(Entry(tripID: UUID(), text: "Best ramen ever").hasWrittenNote)
    }

    @Test func aVoiceNoteTranscriptCounts() {
        #expect(Entry(tripID: UUID(), text: "", audioName: "a.m4a", transcript: "So tired today").hasWrittenNote)
    }

    @Test func aPhotoAloneHasNoNote() {
        #expect(!Entry(tripID: UUID(), text: "", photoNames: ["garden.jpg"]).hasWrittenNote)
    }

    @Test func whitespaceIsNotANote() {
        #expect(!Entry(tripID: UUID(), text: "  \n ", transcript: " ").hasWrittenNote)
    }

    /// Like a voice note added later: indexing starts over, and the old tags stay until new ones replace them.
    @Test func replacingTheNoteTrimsItAndStartsIndexingOver() {
        let entry = Entry(tripID: UUID(), text: "", photoNames: ["p.jpg"], tags: ["garden"], indexingStatus: .failed, indexingFailure: .declined)

        let updated = entry.replacingNote(with: "  Moss everywhere \n")

        #expect(updated.text == "Moss everywhere")
        #expect(updated.indexingStatus == .pending)
        #expect(updated.indexingFailure == nil)
        #expect(updated.tags == ["garden"])
        #expect(updated.id == entry.id)
    }
}
