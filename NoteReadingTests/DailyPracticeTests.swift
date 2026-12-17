import XCTest
@testable import NoteReading

final class DailyPracticeTests: XCTestCase {
    private var tokyo: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }
    private func hit(_ when: Date?, _ correct: Bool = true) -> Attempt {
        Attempt(pitch: StudyPitch(Note(.c, 4)), correct: correct, elapsed: 1, answeredAt: when)
    }

    func testPerAnswerMidnightWithWidgetAndOldSessionDates() throws {
        let midnight = tokyo.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        let now = midnight.addingTimeInterval(120)
        let yesterday = midnight.addingTimeInterval(-1)
        let mixed = SessionRecord(id: UUID(), deckID: "treble", date: now,
            attempts: [hit(yesterday, false), hit(midnight)], completed: false)
        let widget = SessionRecord(id: UUID(), deckID: "widget:day", date: now, attempts: [hit(nil)])
        let old = SessionRecord(id: UUID(), deckID: "names", date: yesterday, attempts: [hit(nil)])
        let days = StudyHistory.dailyPractice([mixed, widget, old], at: now, calendar: tokyo)
        XCTAssertEqual(days.map(\.answers), [0,0,0,0,0,2,2])
        XCTAssertEqual(days.map(\.correct), [0,0,0,0,0,1,2])
        XCTAssertEqual(days.last?.date, midnight)
    }

    func testSevenDayBoundaryFiltersOutdatedMissAndFutureAnswerWithoutChangingHistory() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let start = try XCTUnwrap(tokyo.date(byAdding: .day, value: -6, to: tokyo.startOfDay(for: now)))
        let mixed = SessionRecord(id: UUID(), deckID: "treble", date: start,
            attempts: [hit(start.addingTimeInterval(-1), false), hit(start)], completed: true)
        let future = SessionRecord(id: UUID(), deckID: "names", date: now,
            attempts: [hit(now.addingTimeInterval(1))])
        var history = StudyHistory()
        history.upsert(mixed)
        history.upsert(future)
        let visible = history.recent(at: now, calendar: tokyo)
        XCTAssertEqual(visible.count, 1)
        XCTAssertEqual(visible.first?.attempts.count, 1)
        XCTAssertFalse(try XCTUnwrap(visible.first).completed)
        XCTAssertTrue(StudyHistory.reviewGroups(visible, pendingOnly: false).isEmpty)
        XCTAssertEqual(history.sessions, [mixed, future])
        let days = StudyHistory.dailyPractice(history.sessions, at: now, calendar: tokyo)
        XCTAssertEqual(days.map(\.answers), [1,0,0,0,0,0,0])
        XCTAssertEqual(days, StudyHistory.dailyPractice(visible, at: now, calendar: tokyo))
    }

    func testWeekWithSpringAndFallTimeChangesKeepsAllSevenCalendarDays() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        for month in [3, 11] {
            let now = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: month,
                day: month == 3 ? 10 : 3, hour: 17)))
            let answers = try (0...6).map { offset -> Attempt in
                let date = try XCTUnwrap(cal.date(byAdding: .day, value: -offset, to: now))
                return hit(cal.startOfDay(for: date))
            }
            let record = SessionRecord(id: UUID(), deckID: "treble", date: now, attempts: answers)
            let days = StudyHistory.dailyPractice([record], at: now, calendar: cal)
            XCTAssertEqual(Set(days.map(\.date)).count, 7)
            XCTAssertEqual(days.map(\.answers), [1,1,1,1,1,1,1])
        }
    }
}
