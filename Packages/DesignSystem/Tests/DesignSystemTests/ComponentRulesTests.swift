import SwiftUI
import Testing
@testable import DesignSystem

@Suite("Component rules")
struct ComponentRulesTests {
    /// A finger drifts while talking; only a deliberate slide cancels a voice note.
    @Test func onlyADeliberateSlideCancelsARecording() {
        #expect(!VoiceHoldButton.cancels(after: .zero))
        #expect(!VoiceHoldButton.cancels(after: CGSize(width: -30, height: 20)))
        #expect(VoiceHoldButton.cancels(after: CGSize(width: -80, height: 0)))
        #expect(VoiceHoldButton.cancels(after: CGSize(width: 0, height: -75)))
    }

    /// Three photos fit; a fourth would crowd the stack, so the third circle counts what follows.
    @Test(arguments: [(1, 1), (3, 3), (4, 2), (12, 2)])
    func aStackShowsAtMostThreeCircles(count: Int, shown: Int) {
        #expect(PhotoStack<EmptyView>.shownPhotos(of: count) == shown)
    }
}
