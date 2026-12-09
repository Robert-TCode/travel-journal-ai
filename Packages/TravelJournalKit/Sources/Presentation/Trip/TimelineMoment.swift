import Domain
import Foundation

/// One line of the timeline: a single memory, or the memories of one moment (see `MomentGrouping`) shown as one stack.
/// Grouping is only visual; each capture stays its own entry.
struct TimelineMoment: Identifiable, Equatable {
    let entries: [Entry]
    /// The recap's few words for what the memories share, when it grouped them.
    var name: String? = nil

    var id: UUID { entries[0].id }
    var isGroup: Bool { entries.count > 1 }

    /// Oldest first in, oldest first out. The recap's moments come first, as the model grouped and named them; the rules
    /// group whatever lies between them, so memories added after the recap still stack.
    static func moments(of entries: [Entry], named: [TripStory.Moment]) -> [TimelineMoment] {
        let starts = Dictionary(named.compactMap { moment in moment.entryIDs.first.map { ($0, moment) } }, uniquingKeysWith: { first, _ in first })
        var result: [TimelineMoment] = []
        var loose: [Entry] = []
        var index = 0
        while index < entries.count {
            if let moment = starts[entries[index].id], index + moment.entryIDs.count <= entries.count,
               entries[index..<index + moment.entryIDs.count].map(\.id) == moment.entryIDs {
                result += moments(of: loose)
                loose = []
                result.append(TimelineMoment(entries: Array(entries[index..<index + moment.entryIDs.count]), name: moment.name))
                index += moment.entryIDs.count
            } else {
                loose.append(entries[index])
                index += 1
            }
        }
        return result + moments(of: loose)
    }

    /// Oldest first in, oldest first out.
    static func moments(of entries: [Entry]) -> [TimelineMoment] {
        MomentGrouping.groups(of: entries).map { TimelineMoment(entries: $0) }
    }
}
