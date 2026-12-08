#if DEBUG
import DesignSystem
import Domain
import SwiftUI

/// Developer only: which model answers. Off until turned on here, since every Claude request costs money.
/// Screens read the switch when they open, so flip it before opening a trip or a memory.
/// A confirmation, not a menu: a menu's first item opens under the finger, so a double tap on the pill flipped it.
struct ModelSwitchMenu: View {
    let cloudSwitch: any CloudModelSwitch
    @State private var usesCloud: Bool
    @State private var confirming = false

    init(cloudSwitch: any CloudModelSwitch) {
        self.cloudSwitch = cloudSwitch
        _usesCloud = State(initialValue: cloudSwitch.usesCloud)
    }

    var body: some View {
        Button { confirming = true } label: {
            Label(usesCloud ? "Claude" : "On device", systemImage: usesCloud ? "cloud" : "iphone")
                .font(.dsMeta)
                .foregroundStyle(Palette.secondaryInk)
                .padding(.horizontal, Spacing.s)
                .padding(.vertical, Spacing.xs)
                .background(Palette.fill, in: Capsule())
        }
        .buttonStyle(.plain)
        .confirmationDialog(usesCloud ? "Back to on device?" : "Use Claude?", isPresented: $confirming, titleVisibility: .visible) {
            if usesCloud {
                Button("Use on-device model") { set(false) }
            } else {
                Button("Use Claude") { set(true) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(usesCloud
                ? "Search runs on this iPhone again, recaps go back to Apple's models, and questions about a memory are hidden."
                : "Search, recaps and questions about a memory go through the relay to Claude. Every request costs money.")
        }
    }

    private func set(_ value: Bool) {
        usesCloud = value
        cloudSwitch.usesCloud = value
    }
}
#endif
