import SwiftUI

/// The bottom row that captures a memory, within reach of a thumb: a note field, photo, video and a hold-to-talk voice button.
/// It only reports what the user does; saving, the camera and recording belong to the caller.
public struct CaptureDock<Accessory: View>: View {
    public enum Voice: Equatable, Sendable {
        case idle
        case recording(since: Date)
    }

    @Binding var text: String
    let prompt: String
    let voice: Voice
    let onSave: (() -> Void)?
    let onPhoto: () -> Void
    let onVideo: () -> Void
    let onVoiceBegin: () -> Void
    let onVoiceFinish: () -> Void
    let onVoiceCancel: () -> Void
    let accessory: Accessory

    @State private var willCancel: Bool
    /// Set when a recording is slid away, so the dock shows it going to the bin before the field comes back.
    @State private var discardedAt: Date?

    /// - Parameters:
    ///   - onSave: Nil hides the save button, e.g. while the draft is empty.
    ///   - accessory: Shown above the row, for what the draft already holds (photos waiting to be saved with the note).
    public init(
        text: Binding<String>,
        prompt: String,
        voice: Voice = .idle,
        onSave: (() -> Void)?,
        onPhoto: @escaping () -> Void,
        onVideo: @escaping () -> Void,
        onVoiceBegin: @escaping () -> Void,
        onVoiceFinish: @escaping () -> Void,
        onVoiceCancel: @escaping () -> Void,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.init(
            text: text, prompt: prompt, voice: voice, onSave: onSave, onPhoto: onPhoto, onVideo: onVideo,
            onVoiceBegin: onVoiceBegin, onVoiceFinish: onVoiceFinish, onVoiceCancel: onVoiceCancel,
            willCancel: false, discarded: false, accessory: accessory
        )
    }

    /// `willCancel` and `discarded` let the catalog show those states without a finger on the screen.
    init(
        text: Binding<String>,
        prompt: String,
        voice: Voice,
        onSave: (() -> Void)?,
        onPhoto: @escaping () -> Void,
        onVideo: @escaping () -> Void,
        onVoiceBegin: @escaping () -> Void,
        onVoiceFinish: @escaping () -> Void,
        onVoiceCancel: @escaping () -> Void,
        willCancel: Bool,
        discarded: Bool,
        @ViewBuilder accessory: () -> Accessory
    ) {
        _text = text
        self.prompt = prompt
        self.voice = voice
        self.onSave = onSave
        self.onPhoto = onPhoto
        self.onVideo = onVideo
        self.onVoiceBegin = onVoiceBegin
        self.onVoiceFinish = onVoiceFinish
        self.onVoiceCancel = onVoiceCancel
        self.accessory = accessory()
        _willCancel = State(initialValue: willCancel)
        _discardedAt = State(initialValue: discarded ? .now : nil)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            accessory
            HStack(alignment: .bottom, spacing: Spacing.s) {
                if case .recording(let since) = voice {
                    RecordingStrip(since: since, willCancel: willCancel)
                } else if let discardedAt {
                    DiscardStrip()
                        .task(id: discardedAt) {
                            try? await Task.sleep(for: .seconds(1.2))
                            self.discardedAt = nil
                        }
                } else {
                    field
                    Button("Photo", systemImage: "camera", action: onPhoto)
                        .buttonStyle(.dsIconAction)
                    Button("Video", systemImage: "video", action: onVideo)
                        .buttonStyle(.dsIconAction)
                }
                VoiceHoldButton(
                    isRecording: voice != .idle,
                    willCancel: $willCancel,
                    onBegin: onVoiceBegin,
                    onFinish: onVoiceFinish,
                    onCancel: {
                        if voice != .idle { discardedAt = .now }
                        onVoiceCancel()
                    }
                )
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(Palette.separator).frame(height: 0.5)
        }
        .animation(.snappy(duration: 0.2), value: voice)
        .animation(.snappy(duration: 0.2), value: discardedAt)
    }

    private var field: some View {
        HStack(alignment: .bottom, spacing: Spacing.xs) {
            TextField(prompt, text: $text, axis: .vertical)
                .lineLimit(1...5)
                .font(.dsBody)
                .foregroundStyle(Palette.ink)
                .padding(.vertical, 11)
            if let onSave {
                Button("Save", systemImage: "arrow.up", action: onSave)
                    .labelStyle(.iconOnly)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.onInk)
                    .frame(width: 32, height: 32)
                    .background(Palette.ink, in: Circle())
                    .buttonStyle(.plain)
                    .padding(.bottom, 6)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.leading, Spacing.m)
        .padding(.trailing, onSave == nil ? Spacing.m : 6)
        .frame(minHeight: Size.iconAction)
        .background(Palette.fill, in: RoundedRectangle(cornerRadius: Size.iconAction / 2, style: .continuous))
        .animation(.snappy(duration: 0.2), value: onSave == nil)
    }
}

public extension CaptureDock where Accessory == EmptyView {
    init(
        text: Binding<String>,
        prompt: String,
        voice: Voice = .idle,
        onSave: (() -> Void)?,
        onPhoto: @escaping () -> Void,
        onVideo: @escaping () -> Void,
        onVoiceBegin: @escaping () -> Void,
        onVoiceFinish: @escaping () -> Void,
        onVoiceCancel: @escaping () -> Void
    ) {
        self.init(
            text: text, prompt: prompt, voice: voice, onSave: onSave, onPhoto: onPhoto, onVideo: onVideo,
            onVoiceBegin: onVoiceBegin, onVoiceFinish: onVoiceFinish, onVoiceCancel: onVoiceCancel, accessory: { EmptyView() }
        )
    }
}

/// Replaces the note field while a voice note records: the elapsed time and how to cancel.
struct RecordingStrip: View {
    let since: Date
    let willCancel: Bool

    var body: some View {
        HStack(spacing: Spacing.s) {
            Circle()
                .fill(willCancel ? Palette.secondaryInk : Palette.accent)
                .frame(width: 8, height: 8)
                .symbolEffect(.pulse, isActive: !willCancel)
            TimelineView(.periodic(from: since, by: 1)) { context in
                Text(Duration.seconds(max(0, context.date.timeIntervalSince(since))).formatted(.time(pattern: .minuteSecond)))
                    .font(.dsBody.monospacedDigit())
                    .foregroundStyle(Palette.ink)
            }
            Spacer(minLength: Spacing.s)
            Label(willCancel ? "Release to cancel" : "Slide away to cancel", systemImage: willCancel ? "xmark" : "chevron.left")
                .font(.dsMeta)
                .foregroundStyle(Palette.secondaryInk)
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: Size.iconAction)
        .background(Palette.fill, in: RoundedRectangle(cornerRadius: Size.iconAction / 2, style: .continuous))
    }
}

/// Shown for a moment after a recording is slid away: the mic drops into the bin.
struct DiscardStrip: View {
    @State private var dropped = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: dropped ? "trash.fill" : "trash")
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: dropped)
                .foregroundStyle(Palette.secondaryInk)
                .frame(width: 20)
                .overlay {
                    if !reduceMotion {
                        Image(systemName: "mic.fill")
                            .foregroundStyle(Palette.accent)
                            .offset(x: dropped ? 0 : 140, y: dropped ? 0 : -10)
                            .scaleEffect(dropped ? 0.2 : 1)
                            .opacity(dropped ? 0 : 1)
                    }
                }
            Text("Voice note discarded")
                .font(.dsBody)
                .foregroundStyle(Palette.secondaryInk)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: Size.iconAction)
        .background(Palette.fill, in: RoundedRectangle(cornerRadius: Size.iconAction / 2, style: .continuous))
        .sensoryFeedback(.impact(weight: .light), trigger: dropped)
        .accessibilityElement(children: .combine)
        .onAppear {
            withAnimation(.easeIn(duration: 0.35)) { dropped = true }
        }
    }
}

/// Hold to record, release to keep, slide away and release to cancel.
/// VoiceOver can't hold, so its activation starts and stops instead.
struct VoiceHoldButton: View {
    let isRecording: Bool
    @Binding var willCancel: Bool
    let onBegin: () -> Void
    let onFinish: () -> Void
    let onCancel: () -> Void

    @State private var isHolding = false

    /// Far enough that a finger drifting while talking doesn't cancel by accident.
    static let cancelDistance: CGFloat = 70

    static func cancels(after translation: CGSize) -> Bool {
        (translation.width * translation.width + translation.height * translation.height).squareRoot() > cancelDistance
    }

    private var diameter: CGFloat { isRecording ? 56 : Size.iconAction }

    var body: some View {
        Image(systemName: willCancel ? "xmark" : "mic.fill")
            .font(.system(size: isRecording ? 22 : 17, weight: .medium))
            .foregroundStyle(Palette.onInk)
            .frame(width: diameter, height: diameter)
            .background(willCancel ? Palette.secondaryInk : Palette.accent, in: Circle())
            .contentShape(Circle())
            .gesture(hold)
            .sensoryFeedback(trigger: isRecording) { _, recording in recording ? .start : .stop }
            .sensoryFeedback(.selection, trigger: willCancel)
            .animation(.snappy(duration: 0.2), value: isRecording)
            .animation(.snappy(duration: 0.15), value: willCancel)
            .accessibilityElement()
            .accessibilityLabel(isRecording ? "Stop recording" : "Record a voice note")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                isRecording ? onFinish() : onBegin()
            }
    }

    private var hold: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !isHolding {
                    isHolding = true
                    onBegin()
                }
                willCancel = Self.cancels(after: value.translation)
            }
            .onEnded { value in
                isHolding = false
                willCancel = false
                Self.cancels(after: value.translation) ? onCancel() : onFinish()
            }
    }
}
