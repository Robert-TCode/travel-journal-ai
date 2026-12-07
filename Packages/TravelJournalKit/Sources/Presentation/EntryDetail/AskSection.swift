import DesignSystem
import Domain
import SwiftUI

/// Asking Claude about this memory. Says where the words go before the first tap, and marks every answer as AI-written.
struct AskSection: View {
    @Bindable var viewModel: EntryDetailViewModel
    @FocusState private var editing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader("Ask about this memory")
            HStack(spacing: Spacing.s) {
                TextField("What is this? Why is it famous?", text: $viewModel.question)
                    .font(.dsBody)
                    .focused($editing)
                    .submitLabel(.send)
                    .onSubmit(send)
                    .padding(Spacing.m)
                    .background(Palette.fill, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                if viewModel.isAsking {
                    ProgressView()
                } else {
                    Button("Ask", systemImage: "arrow.up", action: send)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.dsIconAction)
                        .disabled(viewModel.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            Text("Your question and this memory's note, tags, place and date go through the app's relay to Anthropic's Claude. Photos stay on your iPhone.")
                .font(.dsMeta)
                .foregroundStyle(Palette.secondaryInk)
            if let answer = viewModel.answer {
                AnswerCard(answer: answer, label: "Claude")
                if viewModel.canSaveAnswer {
                    Button("Save to trip", systemImage: "bookmark") { Task { await viewModel.saveAnswer() } }
                        .buttonStyle(.dsSecondary)
                } else {
                    StatusLabel("You can save it once tagging finishes.", systemImage: "sparkles")
                }
            }
            if let failure = viewModel.askFailure {
                StatusLabel(message(for: failure), systemImage: "exclamationmark.triangle")
            }
            if viewModel.saveAnswerFailed {
                StatusLabel("Couldn't save the answer. Try again.", systemImage: "exclamationmark.triangle")
            }
        }
    }

    /// The keyboard would cover the answer as it arrives.
    private func send() {
        editing = false
        Task { await viewModel.ask() }
    }

    private func message(for failure: MemoryAnswerError) -> String {
        switch failure {
        case .offline: "No connection. Claude needs the internet to answer."
        case .cloudAccessDenied: "The app couldn't sign in to Claude."
        case .declined: "Claude couldn't answer that one."
        case .notReady: "Claude is busy. Try again in a moment."
        case .unexpected: "Couldn't get an answer this time."
        }
    }
}

/// An AI-written answer: labelled with the model, its question above it, kept visibly apart from the user's own words.
struct AnswerCard: View {
    let answer: SavedAnswer
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label(label, systemImage: "sparkles")
                .font(.dsMeta)
                .foregroundStyle(Palette.secondaryInk)
            Text(answer.question)
                .font(.dsMeta)
                .foregroundStyle(Palette.secondaryInk)
                .italic()
            Text(answer.text)
                .font(.dsBody)
                .foregroundStyle(Palette.ink)
                .textSelection(.enabled)
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsSurface()
    }
}
