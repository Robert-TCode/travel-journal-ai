import Domain
import Foundation
import Testing

@Suite("Trip day number")
struct TripDayNumberTests {
    private let calendar = Calendar(identifier: .gregorian)

    @Test func countsCalendarDaysFromOne() {
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 22))!
        let trip = Trip(name: "Japan", startedAt: start)

        #expect(trip.dayNumber(of: start, calendar: calendar) == 1)
        // Three hours later is past midnight: a new calendar day, not 24 hours.
        #expect(trip.dayNumber(of: calendar.date(byAdding: .hour, value: 3, to: start)!, calendar: calendar) == 2)
        #expect(trip.dayNumber(of: calendar.date(byAdding: .day, value: 9, to: start)!, calendar: calendar) == 10)
    }

    @Test func aDateBeforeTheStartIsStillDayOne() {
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 9))!
        let trip = Trip(name: "Japan", startedAt: start)

        #expect(trip.dayNumber(of: calendar.date(byAdding: .day, value: -1, to: start)!, calendar: calendar) == 1)
    }
}
