import Foundation

public struct Trip: Sendable, Hashable, Identifiable {
    public let id: UUID
    public var name: String
    public let startedAt: Date
    public var endedAt: Date?

    public init(id: UUID = UUID(), name: String, startedAt: Date = .now, endedAt: Date? = nil) {
        self.id = id
        self.name = name
        self.startedAt = startedAt
        self.endedAt = endedAt
    }

    public var isOngoing: Bool { endedAt == nil }
}

extension Trip {
    /// 1 on the day the trip started, counted in calendar days so every screen calls a day the same.
    /// Never below 1: a clock change can stamp an entry slightly before the trip's start.
    public func dayNumber(of date: Date, calendar: Calendar = .current) -> Int {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: startedAt), to: calendar.startOfDay(for: date)).day ?? 0
        return max(days, 0) + 1
    }
}
