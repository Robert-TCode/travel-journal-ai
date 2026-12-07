import DesignSystem
import SwiftUI

/// Records in a sheet; what Save does with the recording is up to the screen that opened it.
struct VoiceRecorderView: View {
    let recording: VoiceRecording
    var hint = "Speak freely. It's saved as audio and transcribed on your iPhone."
    let onSave: () async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if recording.microphoneDenied {
                EmptyStateView(
                    systemImage: "mic.slash",
                    sky: .unknown,
                    title: "Microphone is off",
                    message: "Allow microphone access for Travel Journal in Settings to record voice notes."
                ) {
                    Button("Close") { dismiss() }
                        .buttonStyle(.dsSecondary)
                }
            } else if recording.failed {
                EmptyStateView(
                    systemImage: "mic.badge.xmark",
                    sky: .unknown,
                    title: "Couldn't start recording",
                    message: "Another app may be using the microphone. Try again in a moment."
                ) {
                    Button("Close") { dismiss() }
                        .buttonStyle(.dsSecondary)
                }
            } else {
                recorder
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dsScreenBackground()
        .task { await recording.start() }
        .interactiveDismissDisabled(recording.isRecording)
    }

    private var recorder: some View {
        VStack(spacing: Spacing.l) {
            Spacer()
            Image(systemName: "waveform")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(Palette.onInk)
                .frame(width: 72, height: 72)
                .background(Palette.ink, in: Circle())
                .symbolEffect(.variableColor.iterative, isActive: recording.isRecording)
            elapsedTime
            Text(hint)
                .font(.dsMeta)
                .foregroundStyle(Palette.secondaryInk)
                .multilineTextAlignment(.center)
            Spacer()
            HStack(spacing: Spacing.m) {
                Button {
                    Task { await recording.cancel() }
                    dismiss()
                } label: {
                    Text("Cancel").frame(maxWidth: .infinity)
                }
                .buttonStyle(.dsSecondary)

                Button {
                    Task {
                        await onSave()
                        dismiss()
                    }
                } label: {
                    Text("Save").frame(maxWidth: .infinity)
                }
                .buttonStyle(.dsPrimary)
                .disabled(!recording.isRecording)
            }
        }
        .padding(Spacing.xl)
    }

    private var elapsedTime: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = Int(context.date.timeIntervalSince(recording.startedAt ?? context.date))
            Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                .font(.dsDisplay.monospacedDigit())
                .foregroundStyle(Palette.ink)
        }
    }
}
