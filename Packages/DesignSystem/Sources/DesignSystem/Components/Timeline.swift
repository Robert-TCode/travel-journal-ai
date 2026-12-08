import SwiftUI

public enum Timeline {
    /// Room on the left for the rail and its marks; content starts after it.
    public static let gutter: CGFloat = 28
    /// Where a mark sits, measured from the top of its row, so it lines up with the row's first line of text.
    public static let markCenter: CGFloat = 10
    static let railWidth: CGFloat = 1.5
}

/// Which part of the rail a row draws: the first row starts at its mark, the last one ends there.
public enum TimelineRail: Sendable {
    case through
    case startsHere
    case endsHere
}

/// One stretch of the timeline: the rail runs down the gutter beside the content, with an optional mark at the top.
public struct TimelineRow<Mark: View, Content: View>: View {
    let rail: TimelineRail
    let markCenter: CGFloat
    let mark: Mark
    let content: Content

    /// - Parameter markCenter: How far down the row the mark sits; the default lines up with a first line of body text.
    public init(
        rail: TimelineRail = .through,
        markCenter: CGFloat = Timeline.markCenter,
        @ViewBuilder mark: () -> Mark,
        @ViewBuilder content: () -> Content
    ) {
        self.rail = rail
        self.markCenter = markCenter
        self.mark = mark()
        self.content = content()
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Timeline.gutter)
            .background(alignment: .topLeading) {
                ZStack(alignment: .top) {
                    VStack(spacing: 0) {
                        railSegment(hidden: rail == .startsHere)
                            .frame(height: markCenter)
                        railSegment(hidden: rail == .endsHere)
                    }
                    mark
                        .frame(height: markCenter * 2)
                }
                .frame(width: Timeline.gutter)
            }
    }

    private func railSegment(hidden: Bool) -> some View {
        Rectangle()
            .fill(hidden ? Color.clear : Palette.separator)
            .frame(width: Timeline.railWidth)
    }
}

public extension TimelineRow where Mark == EmptyView {
    init(rail: TimelineRail = .through, @ViewBuilder content: () -> Content) {
        self.init(rail: rail, mark: { EmptyView() }, content: content)
    }
}

/// A day's mark on the timeline, painted with that day's sky. Today wears a ring.
public struct DayDot: View {
    let sky: Sky
    let isToday: Bool
    @Environment(\.colorScheme) private var colorScheme

    public init(sky: Sky, isToday: Bool = false) {
        self.sky = sky
        self.isToday = isToday
    }

    public var body: some View {
        Circle()
            .fill(sky.gradient)
            // A night sky on the dark page needs a stronger edge to read as a dot.
            .overlay { Circle().strokeBorder(Palette.ink.opacity(sky.isDark && colorScheme == .dark ? 0.4 : 0.12), lineWidth: 0.5) }
            .frame(width: 10, height: 10)
            .padding(3)
            .overlay {
                if isToday {
                    Circle().strokeBorder(Palette.ink, lineWidth: 1.5)
                }
            }
            .background(Palette.background, in: Circle())
            .accessibilityHidden(true)
    }
}

/// The title of a day on the timeline. Opaque, so it can stay pinned while the day's memories scroll under it.
public struct DayHeader: View {
    let title: String
    let detail: String?
    let sky: Sky
    let isToday: Bool
    let rail: TimelineRail

    public init(_ title: String, detail: String? = nil, sky: Sky, isToday: Bool = false, rail: TimelineRail = .through) {
        self.title = title
        self.detail = detail
        self.sky = sky
        self.isToday = isToday
        self.rail = rail
    }

    public var body: some View {
        // The padding sits inside the row, so the rail runs unbroken through the header's own height.
        TimelineRow(rail: rail, markCenter: Spacing.s + 11) {
            DayDot(sky: sky, isToday: isToday)
        } content: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(title)
                    .font(.dsTitle)
                    .foregroundStyle(Palette.ink)
                if let detail {
                    Text(detail)
                        .font(.dsMeta)
                        .foregroundStyle(Palette.secondaryInk)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, Spacing.s)
        }
        .background(Palette.background)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Clips anything (a photo, a video still, a sky) to a circle with a thin ring of the page,
/// so overlapping circles stay visibly apart.
public struct RoundPhoto<Content: View>: View {
    let size: CGFloat
    let content: Content

    public init(size: CGFloat = 44, @ViewBuilder content: () -> Content) {
        self.size = size
        self.content = content()
    }

    public var body: some View {
        content
            .frame(width: size, height: size)
            .clipShape(Circle())
            .padding(2)
            .background(Palette.background, in: Circle())
    }
}

/// Captures made close together, shown as one overlapping stack. Past three, the last circle counts the rest.
public struct PhotoStack<Photo: View>: View {
    let count: Int
    let size: CGFloat
    let photo: (Int) -> Photo

    public init(count: Int, size: CGFloat = 36, @ViewBuilder photo: @escaping (Int) -> Photo) {
        self.count = count
        self.size = size
        self.photo = photo
    }

    static func shownPhotos(of count: Int) -> Int {
        count <= 3 ? count : 2
    }

    public var body: some View {
        let shown = Self.shownPhotos(of: count)
        HStack(spacing: -size * 0.3) {
            ForEach(0..<shown, id: \.self) { index in
                RoundPhoto(size: size) { photo(index) }
                    .zIndex(Double(shown - index))
            }
            if count > shown {
                RoundPhoto(size: size) {
                    Text("+\(count - shown)")
                        .font(.dsMeta)
                        .foregroundStyle(Palette.ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Palette.fill)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) photos")
    }
}

/// What the user wrote or said, set apart as a quote. The bar takes the moment's sky.
public struct QuoteText: View {
    let text: String
    let sky: Sky
    @Environment(\.colorScheme) private var colorScheme

    public init(_ text: String, sky: Sky) {
        self.text = text
        self.sky = sky
    }

    public var body: some View {
        Text(text)
            .font(.dsBody)
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Spacing.m)
            .overlay(alignment: .leading) {
                bar.frame(width: 3)
            }
    }

    /// The unknown sky is nearly the light page's color, and a night sky nearly the dark page's,
    /// so either would vanish as a thin bar without help.
    @ViewBuilder
    private var bar: some View {
        if sky.phase == nil {
            Capsule().fill(Palette.secondaryInk.opacity(0.4))
        } else if sky.isDark && colorScheme == .dark {
            Capsule().fill(sky.gradient).overlay(Capsule().fill(Palette.ink.opacity(0.35)))
        } else {
            Capsule().fill(sky.gradient)
        }
    }
}
