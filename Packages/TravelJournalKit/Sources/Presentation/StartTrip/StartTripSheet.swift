import DesignSystem
import Domain
import SwiftUI

/// A small sheet: where you're going, pre-filled with where you are, and Start.
struct StartTripSheet: View {
    @State private var viewModel: StartTripViewModel
    let onStarted: (Trip) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isNameFocused: Bool

    init(dependencies: AppDependencies, onStarted: @escaping (Trip) -> Void) {
        _viewModel = State(initialValue: StartTripViewModel(dependencies: dependencies))
        self.onStarted = onStarted
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Going somewhere?")
                .font(.dsTitle)
                .foregroundStyle(Palette.ink)
            TextField("Destination, e.g. Japan", text: $viewModel.name)
                .font(.dsBody)
                .foregroundStyle(Palette.ink)
                .submitLabel(.go)
                .focused($isNameFocused)
                .onSubmit(start)
                .padding(Spacing.m)
                .background(Palette.fill, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
            if viewModel.failed {
                StatusLabel("Couldn't start the trip. Try again.", systemImage: "exclamationmark.triangle")
            }
            Button(action: start) {
                Text("Start").frame(maxWidth: .infinity)
            }
            .buttonStyle(.dsPrimary)
            .disabled(!viewModel.canStart)
        }
        .padding(Spacing.l)
        .presentationDetents([.height(viewModel.failed ? 260 : 220)])
        .presentationBackground(Palette.background)
        .onAppear { isNameFocused = true }
        .task { await viewModel.suggestName() }
    }

    private func start() {
        Task {
            guard let trip = await viewModel.start() else { return }
            dismiss()
            onStarted(trip)
        }
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        StartTripSheet(dependencies: .preview(trips: []), onStarted: { _ in })
    }
}
