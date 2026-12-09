import Domain
import Foundation

/// One line of the timeline: a single memory, or memories of one moment shown as one stack: photos taken moments
/// apart in one spot, or memories close in time and place that share a topic. Grouping is only visual; each capture
/// stays its own entry.
struct TimelineMoment: Identifiable, Equatable {
    let entries: [Entry]

    var id: UUID { entries[0].id }
    var isGroup: Bool { entries.count > 1 }

    /// Oldest first in, oldest first out.
    static func moments(of entries: [Entry]) -> [TimelineMoment] {
        var moments: [[Entry]] = []
        for entry in entries {
            if let last = moments.last?.last, joins(entry, after: last) {
                moments[moments.count - 1].append(entry)
            } else {
                moments.append([entry])
            }
        }
        return moments.map(TimelineMoment.init)
    }

    /// Ten minutes covers a burst of photos at one viewpoint without merging a lunch with the walk after it.
    static let maximumGap: TimeInterval = 10 * 60
    /// A shared topic is stronger evidence than silence, so it may span a longer visit: a shop, a museum room.
    static let maximumTopicGap: TimeInterval = 30 * 60
    /// About a city block: further apart, it's a different place even within ten minutes.
    static let maximumDistance: Double = 200
    /// Standing in one spot for a quarter of an hour is one moment whatever the tags say: a workshop's
    /// "sparks" and "blade" share no word, but they are the same visit.
    static let sameSpotDistance: Double = 50
    static let sameSpotGap: TimeInterval = 15 * 60

    /// Wordless photos and videos join on time and place alone. Anything with words joins on a shared topic or
    /// landmark, or when taken in the very same spot, so a note never disappears into unrelated photos.
    static func joins(_ entry: Entry, after previous: Entry) -> Bool {
        let gap = entry.createdAt.timeIntervalSince(previous.createdAt)
        guard gap <= maximumTopicGap, isSamePlace(entry, previous) else { return false }
        if gap <= maximumGap, isSilentCapture(entry), isSilentCapture(previous) { return true }
        if gap <= sameSpotGap, let here = entry.coordinate, let there = previous.coordinate,
           distance(here, there) <= sameSpotDistance { return true }
        if let landmark = entry.landmark, landmark == previous.landmark { return true }
        return !topics(of: entry).isDisjoint(with: topics(of: previous))
    }

    /// Without coordinates on both, the place names decide; without those either, time alone.
    private static func isSamePlace(_ entry: Entry, _ previous: Entry) -> Bool {
        if let here = entry.coordinate, let there = previous.coordinate {
            return distance(here, there) <= maximumDistance
        }
        if let here = entry.placeName, let there = previous.placeName {
            return here == there
        }
        return true
    }

    /// The words of the model's tags, singular, without the mood and without words of the place itself.
    /// The model writes "figures" once and "figure" the next time, and "seared salmon" next to "salmon";
    /// everything in Nakano shares "nakano", which says where, not what.
    private static func topics(of entry: Entry) -> Set<String> {
        let place = [entry.placeName, entry.landmark].compactMap { $0?.lowercased() }.joined(separator: " ")
        let words = entry.tags
            .filter { Mood(rawValue: $0) == nil }
            .flatMap { $0.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) }
            .map(String.init)
            .filter { $0.count > 2 && !place.contains($0) }
        return Set(words.map(singular))
    }

    /// Enough English for tags: "figures" → "figure", "boxes" → "box", "glass" stays.
    private static func singular(_ word: String) -> String {
        if word.hasSuffix("ies"), word.count > 4 { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("xes") || word.hasSuffix("ches") || word.hasSuffix("shes") { return String(word.dropLast(2)) }
        if word.hasSuffix("s"), !word.hasSuffix("ss"), word.count > 3 { return String(word.dropLast()) }
        return word
    }

    private static func isSilentCapture(_ entry: Entry) -> Bool {
        entry.hasVisuals && !entry.hasWrittenNote && entry.audioName == nil
    }

    /// Haversine, in meters: exact enough at city scale, and Domain stays free of CoreLocation.
    private static func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let earthRadius = 6_371_000.0
        let dLat = (b.latitude - a.latitude) * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2)
            + cos(a.latitude * .pi / 180) * cos(b.latitude * .pi / 180) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadius * asin(min(1, h.squareRoot()))
    }
}
