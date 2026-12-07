import DesignSystem
import Domain
import Foundation
import SwiftUI

struct RecentEntryRow: View {
    let entry: Entry
    var photoURL: URL?
    var videoURL: URL?
    /// Optional so previews and rows outside the app's root still render.
    @Environment(LiveIndexing.self) private var live: LiveIndexing?

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            if let photoURL {
                PhotoThumbnail(url: photoURL)
            } else if let videoURL {
                VideoStillFill(url: videoURL)
                    .frame(width: PhotoThumbnail.defaultSize, height: PhotoThumbnail.defaultSize)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.thumbnail, style: .continuous))
                    .overlay {
                        Image(systemName: "play.fill")
                            .foregroundStyle(.white)
                            .shadow(radius: 2)
                    }
            } else {
                let sky = Sky(entry: entry)
                SkyThumbnail(sky: sky, size: PhotoThumbnail.defaultSize)
                    .overlay {
                        if entry.audioName != nil {
                            Image(systemName: "waveform")
                                .font(.dsTitle)
                                .foregroundStyle(sky.foreground)
                        }
                    }
            }
            details
            Spacer(minLength: 0)
        }
        .padding(Spacing.m)
        .dsSurface()
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if !entry.text.isEmpty {
                Text(entry.text)
                    .font(.dsBody)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(3)
            }
            if entry.audioName != nil {
                voiceNote
            }
            if let speech = entry.spokenInVideo {
                Label("“\(speech)”", systemImage: "video")
                    .font(.dsMeta)
                    .foregroundStyle(Palette.secondaryInk)
                    .lineLimit(2)
            }
            meta
            indexing
        }
    }

    @ViewBuilder
    private var voiceNote: some View {
        if let transcript = entry.transcript, !transcript.isEmpty {
            Text("“\(transcript)”")
                .font(.dsBody)
                .foregroundStyle(Palette.ink)
                .lineLimit(3)
        } else {
            StatusLabel("Voice note", systemImage: "waveform")
        }
    }

    private var meta: some View {
        HStack(spacing: Spacing.s) {
            Text(entry.createdAt.formatted(date: .omitted, time: .shortened))
            if let place {
                Text(place)
                    .lineLimit(1)
            }
            if let mood {
                MoodLabel(mood)
            }
        }
        .font(.dsMeta)
        .foregroundStyle(Palette.secondaryInk)
    }

    @ViewBuilder
    private var indexing: some View {
        switch entry.indexingStatus {
        case .pending where tags.isEmpty:
            if live?.isIndexing(entry) == true {
                StatusLabel("Tagging…", systemImage: "sparkles")
            } else {
                StatusLabel("Tags will follow", systemImage: "clock")
            }
        case .pending:
            // Tags streaming in: the sparkle says they may still change.
            HStack(spacing: Spacing.xs) {
                Image(systemName: "sparkles")
                    .font(.dsMeta)
                    .foregroundStyle(Palette.secondaryInk)
                    .symbolEffect(.pulse)
                tagChips
            }
        case .failed:
            StatusLabel(entry.indexingFailureText, systemImage: "tag.slash")
        case .done:
            if !tags.isEmpty {
                tagChips
            }
        }
    }

    private var tagChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                ForEach(tags, id: \.self) { TagChip($0) }
            }
        }
    }

    /// "Owakudani · Hakone, Kanagawa": the landmark is what the memory is about, the city is where to find it.
    private var place: String? {
        let parts = [entry.landmark, entry.placeName].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Mood is stored as a tag from a fixed vocabulary; it's shown apart so it doesn't read like a topic.
    private var mood: String? {
        entry.tags.first { Mood(rawValue: $0) != nil }
    }

    private var tags: [String] {
        entry.tags.filter { Mood(rawValue: $0) == nil }
    }
}

#Preview {
    ScrollView {
        VStack(spacing: Spacing.s) {
            RecentEntryRow(entry: Entry(tripID: UUID(), text: "Walked 20k steps today, my feet hurt.", weather: .clear, dayPhase: .night, tags: ["walking", "steps", "tired"], indexingStatus: .done))
            RecentEntryRow(entry: Entry(tripID: UUID(), text: "Ramen near the station", tags: ["ramen", "shoyu", "sta"]))
            RecentEntryRow(entry: Entry(tripID: UUID(), text: "Black ice cream!", placeName: "Hakone, Kanagawa", weather: .cloudy, dayPhase: .day, nearbyPlaces: ["Owakudani"], landmark: "Owakudani"))
            RecentEntryRow(entry: Entry(tripID: UUID(), text: "", audioName: "a.m4a", transcript: "Ferry to Miyajima, windy but sunny.", dayPhase: .day, tags: ["ferry"], indexingStatus: .done))
            RecentEntryRow(entry: Entry(tripID: UUID(), text: "Fahrt nach Hallstatt.", indexingStatus: .failed, indexingFailure: .unsupportedLanguage))
        }
        .padding()
    }
    .dsScreenBackground()
}
