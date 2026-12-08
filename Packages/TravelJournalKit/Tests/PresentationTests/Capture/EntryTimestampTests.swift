import Foundation
import Testing
@testable import Presentation

@Suite("Entry timestamp")
struct EntryTimestampTests {
    private let locale = Locale(identifier: "en_GB")
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func text(_ date: Date) -> String {
        EntryTimestamp.text(for: date, now: self.date(2026, 12, 8, 18), calendar: calendar, locale: locale)
    }

    @Test func todayIsJustTheTime() {
        #expect(text(date(2026, 12, 8, 16, 7)) == "16:07")
    }

    @Test func yesterdaySaysSo() {
        #expect(text(date(2026, 12, 7, 23, 50)) == "Yesterday 23:50")
    }

    @Test func olderDaysGetTheDate() {
        #expect(text(date(2026, 12, 3, 16, 47)) == "3 Dec · 16:47")
    }

    @Test func anotherYearGetsTheYear() {
        #expect(text(date(2025, 8, 14, 19, 5)) == "14 Aug 2025 · 19:05")
    }
}
