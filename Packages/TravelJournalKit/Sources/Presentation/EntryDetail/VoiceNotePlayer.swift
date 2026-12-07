import AVFoundation
import DesignSystem
import SwiftUI

/// Play and pause for the memory's recording: the audio is the memory, the transcript is only for search.
struct VoiceNotePlayer: View {
    let url: URL

    @State private var player: AVPlayer?
    @State private var isPlaying = false
    @State private var duration: Duration?

    var body: some View {
        HStack(spacing: Spacing.m) {
            Button(isPlaying ? "Pause" : "Play voice note", systemImage: isPlaying ? "pause.fill" : "play.fill", action: toggle)
                .buttonStyle(.dsIconAction)
            Image(systemName: "waveform")
                .symbolEffect(.variableColor.iterative, isActive: isPlaying)
            if let duration {
                Text(duration.formatted(.time(pattern: .minuteSecond)))
                    .monospacedDigit()
            }
        }
        .font(.dsMeta)
        .foregroundStyle(Palette.secondaryInk)
        .task {
            if let seconds = try? await AVURLAsset(url: url).load(.duration).seconds, seconds.isFinite {
                duration = .seconds(seconds.rounded())
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { note in
            guard let item = note.object as? AVPlayerItem, item === player?.currentItem else { return }
            isPlaying = false
            player?.seek(to: .zero)
        }
        .onDisappear {
            player?.pause()
            isPlaying = false
        }
    }

    private func toggle() {
        let player = player ?? AVPlayer(url: url)
        self.player = player
        if isPlaying {
            player.pause()
        } else {
            // The default session goes quiet with the silent switch; a voice note played on purpose should be heard.
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            player.play()
        }
        isPlaying.toggle()
    }
}
