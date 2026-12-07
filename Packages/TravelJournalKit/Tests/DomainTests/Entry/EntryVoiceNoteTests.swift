import Foundation
import Testing
@testable import Domain

@Suite("Entry.attachingVoiceNote")
struct EntryVoiceNoteTests {
    /// The memory has to be indexed again to hear the recording, and the old tags stay until new ones replace them.
    @Test func attachingAVoiceNoteMakesTheMemoryPendingAndKeepsItsTags() {
        let tagged = Entry(
            tripID: UUID(), text: "", photoNames: ["a.jpg"], transcript: "stale",
            tags: ["garden"], indexingStatus: .failed, indexingFailure: .unexpected
        )

        let updated = tagged.attachingVoiceNote(named: "note.m4a")

        #expect(updated.audioName == "note.m4a")
        #expect(updated.transcript == nil)
        #expect(updated.indexingStatus == .pending)
        #expect(updated.indexingFailure == nil)
        #expect(updated.tags == ["garden"])
        #expect(updated.photoNames == ["a.jpg"])
        #expect(updated.id == tagged.id)
    }
}
