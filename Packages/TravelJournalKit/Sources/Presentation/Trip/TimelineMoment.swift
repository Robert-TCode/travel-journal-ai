import Domain
import Foundation

/// One line of the timeline: a single memory, or photos taken moments apart in one spot, shown as one stack.
/// Grouping is only visual; each capture stays its own entry.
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
    /// About a city block: further apart, it's a different place even within ten minutes.
    static let maximumDistance: Double = 200

    /// Only wordless photos and videos join: a note or a voice note is a moment of its own and reads as a quote.
    /// Without coordinates on both, the place names decide; without those either, time alone.
    static func joins(_ entry: Entry, after previous: Entry) -> Bool {
        guard isSilentCapture(entry), isSilentCapture(previous),
              entry.createdAt.timeIntervalSince(previous.createdAt) <= maximumGap else { return false }
        if let here = entry.coordinate, let there = previous.coordinate {
            return distance(here, there) <= maximumDistance
        }
        if let here = entry.placeName, let there = previous.placeName {
            return here == there
        }
        return true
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
