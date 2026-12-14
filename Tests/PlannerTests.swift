import Foundation
import XCTest
@testable import AlarmDomain

final class PlannerTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        return value
    }
    private var today: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 5))!
    }
    func testDailySkipKeepsTomorrowAndReservesMondays() {
        let alarm = AlarmItem()
        let skip = SkipRule(day: today, mask: SkipScope.today.rawValue)
        let slots = Planner.slots(for: alarm, skip: skip, now: today, calendar: calendar)
        XCTAssertEqual(slots.first, .weekly([1, 3, 4, 5, 6, 7]))
        XCTAssertEqual(slots.count, 5)
        for case let .fixed(date) in slots {
            XCTAssertGreaterThan(date, today)
            XCTAssertEqual(calendar.component(.weekday, from: date), 2)
            XCTAssertEqual(calendar.component(.hour, from: date), 7)
            XCTAssertEqual(calendar.component(.minute, from: date), 15)
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        XCTAssertEqual(Planner.slots(for: alarm, skip: skip, now: tomorrow, calendar: calendar), [.weekly(Array(1...7))])
    }
    func testMorningBoundary() {
        var alarm = AlarmItem()
        alarm.hour = 12
        let skip = SkipRule(day: today, mask: 1)
        XCTAssertEqual(Planner.slots(for: alarm, skip: skip, now: today, calendar: calendar), [.weekly(Array(1...7))])
    }
    func testDisabledAndNonMatchingWeekday() {
        var alarm = AlarmItem()
        alarm.enabled = false
        XCTAssertEqual(Planner.slots(for: alarm, skip: nil, now: today, calendar: calendar), [])
        alarm.enabled = true
        alarm.weekdays = [3]
        XCTAssertEqual(Planner.slots(for: alarm, skip: SkipRule(day: today, mask: 3), now: today, calendar: calendar), [.weekly([3])])
    }
    func testOneTimeSkippedOrExpired() {
        var alarm = AlarmItem()
        alarm.weekdays = []
        alarm.once = Planner.nextDate(hour: 7, minute: 15, after: today, calendar: calendar)
        XCTAssertEqual(Planner.slots(for: alarm, skip: SkipRule(day: today, mask: 3), now: today, calendar: calendar), [])
        XCTAssertEqual(Planner.slots(for: alarm, skip: nil, now: today.addingTimeInterval(86400), calendar: calendar), [])
    }
    func testStableRegistrationID() {
        let items = [AlarmItem()]
        let first = Planner.registrations(items: items, skip: nil, previous: [], now: today, calendar: calendar)
        let second = Planner.registrations(items: items, skip: nil, previous: first, now: today, calendar: calendar)
        XCTAssertEqual(first, second)
    }
}
