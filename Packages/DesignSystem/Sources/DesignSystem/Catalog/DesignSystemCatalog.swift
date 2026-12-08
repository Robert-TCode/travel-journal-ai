import SwiftUI

/// Every token and component in one scrollable page, for reviewing the system as a whole.
public struct DesignSystemCatalog: View {
    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                skies
                typography
                buttons
                labels
                cards
                timeline
                captureDock
                EmptyStateView(
                    systemImage: "safari",
                    title: "Going somewhere?",
                    message: "Start a trip and every memory lands in it, tinted by the sky you saw."
                ) {
                    Button("Start trip") {}
                        .buttonStyle(.dsPrimary)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(Spacing.l)
        }
        .dsScreenBackground()
    }

    private var skies: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader("Skies")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(Sky.all, id: \.self) { sky in
                    Text(name(of: sky))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(sky.foreground)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .bottomLeading)
                        .padding(6)
                        .background(sky.gradient, in: RoundedRectangle(cornerRadius: Radius.thumbnail, style: .continuous))
                }
            }
        }
    }

    private var typography: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader("Type")
            Text("Japan").font(.dsDisplay)
            Text("Day 3 in Kyoto").font(.dsTitle)
            Text("Best ramen of my life, tiny place near the station.").font(.dsBody)
            Text("Kyoto · 18° clear · 7:40 PM").font(.dsMeta).foregroundStyle(Palette.secondaryInk)
        }
        .foregroundStyle(Palette.ink)
    }

    private var buttons: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader("Buttons")
            HStack {
                Button("Save memory") {}.buttonStyle(.dsPrimary)
                Button("Save") {}.buttonStyle(.dsPrimary).disabled(true)
            }
            Button("Start a new trip") {}.buttonStyle(.dsSecondary)
            HStack(spacing: Spacing.m) {
                Button("Camera", systemImage: "camera") {}.buttonStyle(.dsIconAction)
                Button("Photos", systemImage: "photo.on.rectangle") {}.buttonStyle(.dsIconAction)
                Button("Voice", systemImage: "mic") {}.buttonStyle(.dsIconAction)
                Button("Bike", systemImage: "bicycle") {}.buttonStyle(.dsIconAction(selected: true))
                Spacer()
                Button("End trip") {}.buttonStyle(.dsTextAction)
            }
            let dusk = Sky(phase: .dusk, condition: .clear)
            HStack {
                Button("Save memory") {}.buttonStyle(.dsPrimary(on: dusk))
                Button("Later") {}.buttonStyle(.dsSecondary(on: dusk))
                Spacer()
                Button("End trip") {}.buttonStyle(.dsTextAction(on: dusk))
            }
            .padding(Spacing.l)
            .background(dusk.gradient, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader("Tags and states")
            HStack {
                TagChip("ramen")
                TagChip("onsen")
                TagChip("hiking")
                MoodLabel("amazed")
            }
            HStack {
                TagChip("ramen", onRemove: {})
                TagChip("onsen", onRemove: {})
            }
            HStack(spacing: Spacing.l) {
                StatusLabel("Tagging…", systemImage: "sparkles")
                StatusLabel("Not tagged", systemImage: "tag.slash")
                StatusLabel("Voice note", systemImage: "waveform")
            }
        }
    }

    private var cards: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader("Cards")
            SkyCard(sky: Sky(phase: .dusk, condition: .clear)) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Image(systemName: "bus")
                    Text("Transylvania").font(.dsDisplay)
                    Text("Since Nov 20 · 14 memories · castles, forest").font(.dsMeta).opacity(0.85)
                }
            }
            SkyCard(sky: Sky(phase: .goldenHour, condition: .clear)) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Image(systemName: "bicycle")
                    Text("Tuscany").font(.dsTitle)
                    Text("May 3 – 12 · 22 memories").font(.dsMeta).opacity(0.85)
                }
            }
            HStack(spacing: Spacing.m) {
                SkyThumbnail(sky: Sky(phase: .night, condition: .clear))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bonfire after the hike").font(.dsBody).foregroundStyle(Palette.ink)
                    Text("6:10 PM · bonfire · friends").font(.dsMeta).foregroundStyle(Palette.secondaryInk)
                }
                Spacer()
            }
            .padding(Spacing.s)
            .dsSurface()
        }
    }

    private var timeline: some View {
        let golden = Sky(phase: .goldenHour, condition: .clear)
        let cloudyDay = Sky(phase: .day, condition: .cloudy)
        let night = Sky(phase: .night, condition: .clear)
        return VStack(alignment: .leading, spacing: 0) {
            SectionHeader("Timeline")
                .padding(.bottom, Spacing.s)
            DayHeader("Day 3", detail: "Hakone", sky: golden, rail: .startsHere)
            TimelineRow {
                HStack(spacing: Spacing.m) {
                    RoundPhoto { golden.gradient }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Owakudani").font(.dsBody.weight(.semibold)).foregroundStyle(Palette.ink)
                        HStack { TagChip("ice cream"); MoodLabel("amazed") }
                    }
                }
                .padding(.vertical, Spacing.s)
            }
            TimelineRow {
                QuoteText("Black ice cream! Tastes like plain vanilla, looks like lava.", sky: golden)
                    .padding(.vertical, Spacing.s)
            }
            TimelineRow {
                HStack(spacing: Spacing.m) {
                    PhotoStack(count: 5) { index in
                        [cloudyDay, golden, night][index % 3].gradient
                    }
                    Text("Ropeway over the crater").font(.dsMeta).foregroundStyle(Palette.secondaryInk)
                }
                .padding(.vertical, Spacing.s)
            }
            DayHeader("Day 4", detail: "Today · Kyoto", sky: night, isToday: true)
            TimelineRow {
                HStack(spacing: Spacing.m) {
                    PhotoStack(count: 3) { index in [cloudyDay, golden, night][index].gradient }
                    Text("Fushimi Inari").font(.dsMeta).foregroundStyle(Palette.secondaryInk)
                }
                .padding(.vertical, Spacing.s)
            }
            TimelineRow {
                QuoteText("Night walk in Gion, lanterns everywhere.", sky: night)
                    .padding(.vertical, Spacing.s)
            }
            DayHeader("Day 1", detail: "Unknown sky", sky: .unknown, rail: .endsHere)
                .padding(.top, Spacing.l)
        }
    }

    private var captureDock: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader("Capture dock")
            dockSample(text: "", voice: .idle, willCancel: false)
            dockSample(text: "Matcha soft serve, way too sweet", voice: .idle, willCancel: false, withPhoto: true)
            dockSample(text: "", voice: .recording(since: .now.addingTimeInterval(-7)), willCancel: false)
            dockSample(text: "", voice: .recording(since: .now.addingTimeInterval(-12)), willCancel: true)
            dockSample(text: "", voice: .idle, willCancel: false, discarded: true)
            dockSample(text: "", voice: .idle, willCancel: false, linked: true)
            dockSample(text: "So quiet up here", voice: .idle, willCancel: false, linked: true)
        }
    }

    private func dockSample(
        text: String,
        voice: CaptureDock<AnyView>.Voice,
        willCancel: Bool,
        discarded: Bool = false,
        withPhoto: Bool = false,
        linked: Bool = false
    ) -> some View {
        CaptureDock(
            text: .constant(text),
            prompt: "What happened?",
            voice: voice,
            onSave: text.isEmpty && !withPhoto ? nil : {},
            onPhoto: {},
            onVideo: {},
            onVoiceBegin: {},
            onVoiceFinish: {},
            onVoiceCancel: {},
            willCancel: willCancel,
            discarded: discarded
        ) {
            AnyView(Group {
                if linked {
                    LinkedCaptureChip("Adding to this photo", onDetach: {}) {
                        Sky(phase: .goldenHour, condition: .clear).gradient
                    }
                }
                if withPhoto {
                    Sky(phase: .day, condition: .clear).gradient
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.thumbnail, style: .continuous))
                }
            })
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
    }

    private func name(of sky: Sky) -> String {
        guard let phase = sky.phase else { return "unknown" }
        return "\(phase.rawValue)\n\(sky.condition.rawValue)"
    }
}

#Preview("Light") {
    DesignSystemCatalog()
}

#Preview("Dark") {
    DesignSystemCatalog()
        .preferredColorScheme(.dark)
}
