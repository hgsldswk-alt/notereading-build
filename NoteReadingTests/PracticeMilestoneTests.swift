import XCTest
@testable import NoteReading

final class PracticeMilestoneTests: XCTestCase {
    private func calendar(_ name: String = "Asia/Tokyo") throws -> Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = try XCTUnwrap(TimeZone(identifier: name))
        return result
    }

    private func day(_ calendar: Calendar, _ year: Int, _ month: Int, _ day: Int,
                     hour: Int = 12) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }

    private func offset(_ date: Date, _ delta: Int, _ calendar: Calendar) throws -> Date {
        try XCTUnwrap(calendar.date(byAdding: .day, value: delta, to: date))
    }

    private func record(_ date: Date, _ answers: [Bool] = [true], deck: String = "treble",
                        completed: Bool = true) -> SessionRecord {
        let pitch = StudyPitch(Note(.c, 4))
        return SessionRecord(id: UUID(), deckID: deck, date: date, attempts: answers.map {
            Attempt(pitch: pitch, correct: $0, elapsed: 1)
        }, completed: completed)
    }

    private func priorDays(_ count: Int, endingAt today: Date, calendar: Calendar) throws -> [SessionRecord] {
        try (0..<count).map { index in
            record(try offset(today, index - count, calendar))
        }
    }

    private func streak(_ count: Int, on date: Date) -> [SessionRecord] {
        stride(from: 0, to: count, by: 10).map { first in
            let length = min(10, count - first)
            return record(date, Array(repeating: true, count: length), completed: length == 10)
        }
    }

    func testEachThresholdCrossedMidRoundSurvivesALaterMistake() throws {
        let cal = try calendar()
        let today = try day(cal, 2026, 12, 15)
        for threshold in [50, 100, 500] {
            var history = StudyHistory()
            history.sessions = streak(threshold - 2, on: today)
            let current = record(today, [true, true, true, false, true])
            let expected: [PracticeMilestone] = [.correct(threshold)]
            XCTAssertEqual(history.milestones(in: current, calendar: cal), expected)
            history.upsert(current)
            history.streak = 1
            history.bestStreak = threshold + 1
            let original = history.sessions
            XCTAssertEqual(history.milestones(in: current, calendar: cal), expected)
            XCTAssertEqual(history.milestones(in: current, calendar: cal), expected)
            XCTAssertEqual(history.sessions, original)
            XCTAssertEqual(history.milestones(in: record(today), calendar: cal), [])
        }
    }

    func testAlreadyCrossedThresholdAndWrongAnswerBeforeCrossingAreIgnored() throws {
        let cal = try calendar()
        let now = try day(cal, 2026, 12, 15)
        for threshold in [50, 100, 500] {
            var history = StudyHistory()
            history.sessions = streak(threshold, on: now)
            XCTAssertEqual(history.milestones(in: record(now, [true, true]), calendar: cal), [])
            history.sessions = streak(threshold - 1, on: now)
            XCTAssertEqual(history.milestones(in: record(now, [false, true]), calendar: cal), [])
            history.upsert(record(now, [false], completed: false))
            XCTAssertEqual(history.milestones(in: record(now), calendar: cal), [])
        }
    }

    func testWidgetAnswersNeitherExtendNorBreakAnAppStreak() throws {
        let cal = try calendar()
        let today = try day(cal, 2026, 12, 15)
        var history = StudyHistory()
        history.sessions = streak(49, on: today)
        let widget = record(today, [true], deck: "widget:treble")
        XCTAssertEqual(history.milestones(in: widget, calendar: cal), [])
        history.upsert(widget)
        history.upsert(record(today, [false], deck: "widget:black", completed: false))
        history.upsert(record(today, []))
        let review = record(today, [true], deck: "review")
        XCTAssertEqual(history.milestones(in: review, calendar: cal), [.correct(50)])
    }

    func testHomeReviewAndOrdinaryRoundsShareAStreakButOnlyOneFirstResultPerDay() throws {
        let cal = try calendar()
        let today = try day(cal, 2026, 1, 2)
        let yesterday = try offset(today, -1, cal)
        var history = StudyHistory()
        history.sessions = try priorDays(6, endingAt: today, calendar: cal)
        history.sessions += streak(43, on: yesterday)
        history.upsert(record(today, [], completed: true))
        history.upsert(record(today, [true], deck: "widget:bass"))
        let review = record(today, [true], deck: "review")
        history.upsert(review)
        XCTAssertEqual(history.milestones(in: review, calendar: cal), [.correct(50), .days(7)])
        let second = record(today, [true], deck: "recorder")
        history.upsert(second)
        XCTAssertEqual(history.milestones(in: second, calendar: cal), [])
        XCTAssertEqual(history.milestones(in: review, calendar: cal), [.correct(50), .days(7)])
    }

    func testSevenAndThirtyDoNotRepeatTheNextDayOrEverySubsequentDay() throws {
        let cal = try calendar()
        let today = try day(cal, 2024, 3, 1)
        for count in [6, 7, 8, 29, 30, 31, 38] {
            var history = StudyHistory()
            history.sessions = try priorDays(count - 1, endingAt: today, calendar: cal)
            let current = record(today, [false])
            let expected: [PracticeMilestone] = count == 7 || count == 30 ? [.days(count)] : []
            XCTAssertEqual(history.milestones(in: current, calendar: cal), expected)
            history.upsert(current)
            XCTAssertEqual(history.milestones(in: record(today), calendar: cal), [])
        }
    }

    func testWidgetsEmptyRoundsAndRepeatDaysCannotFillAMissingDate() throws {
        let cal = try calendar()
        let today = try day(cal, 2026, 12, 15)
        var history = StudyHistory()
        history.sessions = try priorDays(7, endingAt: today, calendar: cal)
        let removed = history.sessions.remove(at: 3)
        history.upsert(record(removed.date, [true], deck: "widget:treble"))
        history.upsert(record(removed.date, [], completed: true))
        history.upsert(record(try offset(today, -1, cal)))
        XCTAssertEqual(history.milestones(in: record(today), calendar: cal), [])
    }

    func testPartialPracticeCountsForDaysButOnlyARealResultCanShowTheBadge() throws {
        let cal = try calendar()
        let today = try day(cal, 2026, 12, 15)
        var history = StudyHistory()
        history.sessions = try priorDays(6, endingAt: today, calendar: cal)
        history.sessions[2].completed = false
        let unfinished = record(today, [false], completed: false)
        XCTAssertEqual(history.milestones(in: unfinished, calendar: cal), [])
        XCTAssertEqual(history.milestones(in: record(today, []), calendar: cal), [])
        XCTAssertEqual(history.milestones(in: record(today, deck: "widget:treble"), calendar: cal), [])
        history.upsert(unfinished)
        XCTAssertEqual(history.milestones(in: record(today), calendar: cal), [.days(7)])
    }

    func testUsesLocalCalendarAcrossBothDaylightSavingTransitions() throws {
        let cal = try calendar("America/Los_Angeles")
        for (month, lastDay) in [(3, 10), (11, 3)] {
            let today = try day(cal, 2026, month, lastDay, hour: 0)
            var history = StudyHistory()
            history.sessions = try priorDays(6, endingAt: today, calendar: cal)
            XCTAssertEqual(history.milestones(in: record(today), calendar: cal), [.days(7)])
            let late = try day(cal, 2026, month, lastDay, hour: 23)
            history.upsert(record(today))
            XCTAssertEqual(history.milestones(in: record(late), calendar: cal), [])
        }
    }
}
