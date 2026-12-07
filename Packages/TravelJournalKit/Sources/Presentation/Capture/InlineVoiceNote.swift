import DesignSystem
import SwiftUI

/// Under the picked photos or video: one tap records right here, no sheet, and Save keeps whatever was said.
/// The prompt is the obvious next step after picking a photo, so telling its story costs one tap.
struct InlineVoiceNote: View {
    let voice: VoiceRecording
    /// "photo", "photos" or "video", for the prompt.
    let subject: String
    let onDone: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if voice.isRecording {
                recording
            } else {
                prompt
            }
            if voice.microphoneDenied {
                StatusLabel("Microphone is off. Allow it for Travel Journal in Settings.", systemImage: "mic.slash")
            } else if voice.failed {
                StatusLabel("Couldn't start recording. Try again in a moment.", systemImage: "mic.badge.xmark")
            } else if voice.tooShort {
                StatusLabel("Too short to keep. Speak a little longer.", systemImage: "waveform.slash")
            }
        }
    }

    private var prompt: some View {
        Button {
            Task { await voice.start() }
        } label: {
            HStack(spacing: Spacing.s) {
                Image(systemName: "mic.fill")
                    .foregroundStyle(Palette.onInk)
                    .frame(width: 32, height: 32)
                    .background(Palette.accent, in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text("Say something about this \(subject)")
                        .font(.dsBody.weight(.semibold))
                        .foregroundStyle(Palette.ink)
                    Text("Tap and talk. Save keeps it with the \(subject).")
                        .font(.dsMeta)
                        .foregroundStyle(Palette.secondaryInk)
                }
                Spacer(minLength: 0)
            }
            .padding(Spacing.s)
            .background(Palette.fill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var recording: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "waveform")
                .foregroundStyle(Palette.onInk)
                .frame(width: 32, height: 32)
                .background(Palette.accent, in: Circle())
                .symbolEffect(.variableColor.iterative, isActive: true)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = max(0, Int(context.date.timeIntervalSince(voice.startedAt ?? context.date)))
                Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                    .font(.dsBody.monospacedDigit())
                    .foregroundStyle(Palette.ink)
            }
            Text("Listening…")
                .font(.dsMeta)
                .foregroundStyle(Palette.secondaryInk)
            Spacer(minLength: 0)
            Button("Discard", systemImage: "xmark") {
                Task { await voice.cancel() }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(Palette.secondaryInk)
            .frame(width: 32, height: 32)
            Button("Done") {
                Task { await onDone() }
            }
            .font(.dsBody.weight(.semibold))
            .buttonStyle(.plain)
            .foregroundStyle(Palette.accent)
            .padding(.trailing, Spacing.s)
        }
        .padding(Spacing.s)
        .background(Palette.fill, in: Capsule())
    }
}
