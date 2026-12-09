import DesignSystem
import Domain
import SwiftUI

/// One moment on the timeline. A single memory opens on tap; a stack opens as a carousel of its memories.
struct MomentRow: View {
    let moment: TimelineMoment
    let rail: TimelineRail
    let dayPlace: String?
    let media: TimelineMedia
    let isStarred: (Entry) -> Bool

    var body: some View {
        TimelineRow(rail: rail) {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if moment.isGroup {
                    stack
                } else {
                    ForEach(moment.entries) { entry in
                        NavigationLink(value: EntryRoute(entry)) {
                            EntryMoment(entry: media.displayed(entry), place: place(of: entry), media: media, isStarred: isStarred(entry))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, Spacing.s)
        }
    }

    /// A landmark always; a city only when it isn't the day's.
    private func place(of entry: Entry) -> String? {
        entry.landmark ?? entry.city.flatMap { $0 == dayPlace ? nil : $0 }
    }

    private var stack: some View {
        let first = moment.entries[0]
        let visuals = moment.entries.flatMap(media.visuals(of:))
        let words = moment.entries.lazy.compactMap(\.firstWords).first
        let count = moment.entries.allSatisfy { !$0.hasWrittenNote && $0.audioName == nil }
            ? "\(visuals.count) \(visuals.count == 1 ? "capture" : "captures")"
            : "\(moment.entries.count) memories"
        // A starred memory inside a closed stack would otherwise hide the recap's star.
        let starred = moment.entries.contains(where: isStarred)
        let title = moment.name ?? place(of: first)
        let route = MomentRoute(entryIDs: moment.entries.map(\.id), tripID: first.tripID, selectedID: first.id)
        return NavigationLink(value: route) {
            HStack(spacing: Spacing.m) {
                if visuals.isEmpty {
                    RoundPhoto(size: 44) {
                        ZStack {
                            Sky(entry: first).gradient
                            Image(systemName: "quote.opening").foregroundStyle(Sky(entry: first).foreground)
                        }
                    }
                } else {
                    PhotoStack(count: visuals.count, size: 44) { index in
                        MediaCircleContent(visual: visuals[index], sky: Sky(entry: first))
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    if let title {
                        Text(title)
                            .font(.dsBody.weight(.semibold))
                            .foregroundStyle(Palette.ink)
                    }
                    if let words {
                        Text("“\(words)”")
                            .font(.dsMeta)
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                    }
                    HStack(spacing: Spacing.s) {
                        if starred { StarMark() }
                        Text("\(EntryTimestamp.time(of: first.createdAt)) · \(count)")
                            .foregroundStyle(Palette.secondaryInk)
                    }
                    .font(.dsMeta)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens each one to swipe through")
    }
}

private extension Entry {
    /// The note, else what was said: a stack shows a line of it, so words are never fully hidden.
    var firstWords: String? {
        [text, transcript ?? ""]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }
}

/// What the timeline needs from the outside: where media lives and the live state of indexing.
struct TimelineMedia {
    let photoURLs: (Entry) -> [URL]
    let videoURL: (Entry) -> URL?
    let displayed: (Entry) -> Entry

    enum Visual {
        case photo(URL)
        case video(URL)
    }

    func visuals(of entry: Entry) -> [Visual] {
        (videoURL(entry).map { [.video($0)] } ?? []) + photoURLs(entry).map(Visual.photo)
    }
}

/// One memory: a round photo with its place and tags, and the user's words as quotes.
private struct EntryMoment: View {
    let entry: Entry
    let place: String?
    let media: TimelineMedia
    let isStarred: Bool
    @Environment(LiveIndexing.self) private var live: LiveIndexing?

    private var sky: Sky { Sky(entry: entry) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if entry.hasVisuals {
                visualHeader
            }
            if !entry.text.isEmpty {
                QuoteText(entry.text, sky: sky)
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
            if !entry.hasVisuals {
                meta
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var visualHeader: some View {
        HStack(spacing: Spacing.m) {
            visuals
            VStack(alignment: .leading, spacing: 2) {
                if let place {
                    Text(place)
                        .font(.dsBody.weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                }
                meta
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var visuals: some View {
        let all = media.visuals(of: entry)
        if all.count == 1 {
            RoundPhoto(size: 48) { MediaCircleContent(visual: all[0], sky: sky) }
        } else {
            PhotoStack(count: all.count, size: 44) { MediaCircleContent(visual: all[$0], sky: sky) }
        }
    }

    @ViewBuilder
    private var voiceNote: some View {
        if let transcript = entry.transcript, !transcript.isEmpty {
            QuoteText("“\(transcript)”", sky: sky)
        } else {
            StatusLabel("Voice note", systemImage: "waveform")
        }
    }

    /// Time, mood and a few tags. While indexing runs, a quiet sign that more is coming.
    private var meta: some View {
        HStack(spacing: Spacing.s) {
            if isStarred { StarMark() }
            Text(EntryTimestamp.time(of: entry.createdAt))
            if entry.audioName != nil && !entry.hasVisuals {
                Image(systemName: "waveform")
            }
            if !entry.hasVisuals, let place {
                Text(place).lineLimit(1)
            }
            if let mood = entry.tags.first(where: { Mood(rawValue: $0) != nil }) {
                MoodLabel(mood)
            }
            ForEach(entry.tags.filter { Mood(rawValue: $0) == nil }.prefix(2), id: \.self) { tag in
                Text(tag)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Palette.fill, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                    .lineLimit(1)
            }
            if entry.indexingStatus == .pending && live?.isIndexing(entry) == true {
                Image(systemName: "sparkles")
                    .symbolEffect(.pulse)
                    .accessibilityLabel("Tagging")
            }
        }
        .font(.dsMeta)
        .foregroundStyle(Palette.secondaryInk)
    }
}

/// A photo or a video still, filling a circle; the sky stands in until it loads.
private struct MediaCircleContent: View {
    let visual: TimelineMedia.Visual
    let sky: Sky

    var body: some View {
        ZStack {
            sky.gradient
            switch visual {
            case .photo(let url):
                PhotoFill(url: url)
            case .video(let url):
                VideoStillFill(url: url)
                Image(systemName: "play.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                    .shadow(radius: 2)
            }
        }
    }
}

/// The recap's star on a memory: a mark, not a sentence, so the user's own words stay the only text.
private struct StarMark: View {
    var body: some View {
        Image(systemName: "star.fill")
            .font(.dsMeta)
            .foregroundStyle(Palette.accent)
            .accessibilityLabel("Highlight")
    }
}
