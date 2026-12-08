import DesignSystem
import Domain
import SwiftUI

/// On top of an ended trip: the recap, or the offer to make one. Never made on its own: only a tap spends a model call,
/// and the button says where the notes go before they go anywhere.
struct RecapSection: View {
    let viewModel: TripViewModel
    /// A long intro starts folded, so the timeline stays near the top.
    @State private var isExpanded = false
    private static let foldedLines = 4

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if let story = viewModel.story {
                recap(story)
            } else {
                offer(title: "Make a recap", detail: "A title, a short intro, a name for each day and the moments that stand out. Your own words and photos stay as they are.")
            }
            if let failure = viewModel.storyFailure {
                StatusLabel(message(for: failure), systemImage: "exclamationmark.triangle")
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsSurface()
    }

    private func recap(_ story: TripStory) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(story.title)
                .font(.dsTitle)
                .foregroundStyle(Palette.ink)
            Text(story.text)
                .font(.dsBody)
                .foregroundStyle(Palette.ink)
                .lineLimit(isExpanded ? nil : Self.foldedLines)
            if story.text.count > 220 || story.text.contains("\n") {
                Button(isExpanded ? "Show less" : "Read more") {
                    withAnimation { isExpanded.toggle() }
                }
                .font(.dsMeta)
                .foregroundStyle(Palette.accent)
            }
            StatusLabel("Recap written \(location(of: story.writer)) · starred below", systemImage: story.writer == .onDevice ? "iphone" : "cloud")
            if !viewModel.storyIsCurrent {
                StatusLabel("New memories since this recap.", systemImage: "sparkles")
                offer(title: "Update recap", detail: nil)
            }
        }
    }

    @ViewBuilder
    private func offer(title: String, detail: String?) -> some View {
        if viewModel.isWritingStory {
            HStack(spacing: Spacing.s) {
                ProgressView()
                Text("Writing your recap \(location(of: viewModel.writer))…")
                    .font(.dsMeta)
                    .foregroundStyle(Palette.secondaryInk)
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.s) {
                if let detail {
                    Text(detail)
                        .font(.dsBody)
                        .foregroundStyle(Palette.ink)
                }
                Button(title) { Task { await viewModel.makeRecap() } }
                    .buttonStyle(.dsPrimary)
                Text(disclosure(viewModel.writer, updating: viewModel.story != nil))
                    .font(.dsMeta)
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
    }

    private func location(of writer: TripStory.Writer) -> String {
        switch writer {
        case .onDevice: "on this iPhone"
        case .privateCloudCompute: "with Private Cloud Compute"
        case .claude: "by Claude"
        }
    }

    /// It names what the tap writes: under a recap by another model, "written on this iPhone" read as being about that one.
    private func disclosure(_ writer: TripStory.Writer, updating: Bool) -> String {
        let what = updating ? "the update" : "the recap"
        return switch writer {
        case .onDevice: "\(updating ? "The update" : "The recap") is written on this iPhone. Nothing leaves it."
        case .privateCloudCompute: "Your notes are sent to Apple's Private Cloud Compute to write \(what). Photos stay on your iPhone."
        case .claude: "Your notes for this trip are sent through the app's relay to Anthropic's Claude to write \(what). Photos stay on your iPhone."
        }
    }

    private func message(for failure: TripStoryError) -> String {
        switch failure {
        case .tooLong: "This trip is too long for a recap."
        case .notReady: "Apple Intelligence is busy or not ready. Try again in a moment."
        case .unsupportedLanguage: "Recaps can only be written from English notes for now."
        case .declined: "Couldn't write a recap for this trip."
        case .noEntries: "Add a memory first, then make a recap."
        case .offline: "No connection. The recap needs the internet; try again later."
        case .cloudAccessDenied: "The app couldn't sign in to the cloud model, so the recap can't be written."
        case .unexpected: "Couldn't write the recap this time."
        }
    }
}
