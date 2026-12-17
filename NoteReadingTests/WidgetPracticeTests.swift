import Foundation
import XCTest
@testable import NoteReading

final class WidgetPracticeTests: XCTestCase {
    private var folder: URL!
    private var store: WidgetPracticeStore!

    override func setUp() {
        super.setUp()
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        store = WidgetPracticeStore(folder: folder)
    }

    override func tearDown() {
        if let folder { try? FileManager.default.removeItem(at: folder) }
        super.tearDown()
    }

    func testEveryPresetHasOneCorrectOptionOnBothSurfaces() throws {
        for pitch in StudyDeck.presets.flatMap(\.pitches) {
            let q = WidgetNoteQuestion(pitch: pitch)
            XCTAssertEqual(Set(q.choices.map(\.pitchClass)).count, 4)
            XCTAssertEqual(q.choices.filter { $0.pitchClass == pitch.note.pitchClass }.count, 1)
            XCTAssertEqual(Set(q.pair).count, 2)
            XCTAssertEqual(q.pair.filter { q.choices[$0].pitchClass == pitch.note.pitchClass }.count, 1)
            for style in ReadingLabels.allCases {
                XCTAssertEqual(Set(q.choices.map { WidgetNoteQuestion.label($0, style: style) }).count, 4)
            }
        }
    }

    func testLockScreenRouteAndStaleClickAcrossProcesses() throws {
        let second = WidgetPracticeStore(folder: folder)
        let item = try store.snapshot()
        XCTAssertEqual(item.deck.id, StudyDeck.treble.id)
        let url = try XCTUnwrap(item.question.url)
        let id = try XCTUnwrap(WidgetPracticeStore.questionID(from: url))
        XCTAssertEqual(try second.snapshot(questionID: id).question, item.question)
        let index = try XCTUnwrap(item.question.choices.firstIndex(of: item.question.pitch.note))
        let newItem = try second.answer(questionID: id, index: index)
        XCTAssertTrue(newItem.previous?.correct == true)
        XCTAssertEqual(newItem.today, 1)
        XCTAssertNotEqual(item.question.pitch, newItem.question.pitch)
        XCTAssertThrowsError(try store.answer(questionID: id, index: index))
        XCTAssertThrowsError(try store.snapshot(questionID: id))
        XCTAssertEqual(try store.snapshot().question, newItem.question)
        XCTAssertEqual(try store.snapshot().today, 1)
        XCTAssertNil(WidgetPracticeStore.questionID(from: try XCTUnwrap(URL(string: "notereading://widget/\(id)?answer=0"))))
        XCTAssertNil(WidgetPracticeStore.questionID(from: try XCTUnwrap(URL(string: "notereading://other/\(id)"))))
    }

    func testMissReturnsAfterOneOtherQuestionAndDoesNotAdvanceOtherDeck() throws {
        let old = try store.snapshot()
        let bass = try store.snapshot(deckID: "bass")
        let wrong = try XCTUnwrap(old.question.choices.firstIndex { $0 != old.question.pitch.note })
        let next = try store.answer(questionID: old.question.id, index: wrong)
        XCTAssertEqual(next.previous?.correct, false)
        XCTAssertNotEqual(next.question.pitch, old.question.pitch)
        XCTAssertEqual(next.today, 0)
        let right = try XCTUnwrap(next.question.choices.firstIndex(of: next.question.pitch.note))
        let retry = try store.answer(questionID: next.question.id, index: right)
        XCTAssertEqual(retry.question.pitch, old.question.pitch)
        XCTAssertEqual(try store.snapshot(deckID: "bass").question, bass.question)
    }

    func testSettingsAndRemovedDeckInvalidateOldButtons() throws {
        var history = StudyHistory()
        let deck = StudyDeck(id: "class", title: "Class 1", pitches: [StudyPitch(Note(.d, 4))], source: .imported)
        history.decks = [deck]
        try store.sync(history: &history, labels: .katakana) { _ in }
        let item = try store.snapshot(deckID: "class")
        XCTAssertEqual(item.label(item.question.pitch.note), "レ")
        try store.sync(history: &history, labels: .letters) { _ in }
        XCTAssertThrowsError(try store.answer(questionID: item.question.id, index: 0))
        let other = try store.snapshot(deckID: "class")
        XCTAssertEqual(other.label(other.question.pitch.note), "D")
        XCTAssertThrowsError(try store.answer(questionID: other.question.id, index: 4))
        history.decks = []
        try store.sync(history: &history, labels: .letters) { _ in }
        XCTAssertThrowsError(try store.answer(questionID: other.question.id, index: 0))
        XCTAssertEqual(try store.snapshot(deckID: "class").deck.id, "treble")
    }

    func testMergeCanRetryAfterFailedWriteWithoutChangingRegularRoundOrQuota() throws {
        var history = StudyHistory()
        let question = try store.snapshot().question
        try store.answer(questionID: question.id, index: 0)
        let later = SessionRecord(id: UUID(), deckID: "treble", date: Date().addingTimeInterval(60))
        history.upsert(later)
        XCTAssertThrowsError(try store.sync(history: &history, labels: .letters) { _ in
            throw WidgetPracticeStore.Failure.unavailable
        })
        XCTAssertEqual(history.sessions, [later])
        let disk = HistoryDisk(file: folder.appendingPathComponent("test-host.json"))
        var interrupted = history
        XCTAssertThrowsError(try store.sync(history: &interrupted, labels: .letters) { copy in
            try disk.write(copy)
            throw WidgetPracticeStore.Failure.unavailable
        })
        var recovered = try disk.read()
        try store.sync(history: &recovered, labels: .letters, persist: disk.write)
        try store.sync(history: &recovered, labels: .letters) { _ in XCTFail("Queue already acknowledged") }
        XCTAssertEqual(recovered.sessions.map(\.id), [question.id, later.id])
        XCTAssertFalse(recovered.sessions[0].completed)
        XCTAssertEqual(recovered.sessions[0].attempts.count, 1)
        XCTAssertEqual(recovered.sessions[0].deckID, "widget:treble")
        XCTAssertEqual(recovered.weekly.used, 0)
    }

    func testTodayResetsAtLocalMidnightWithoutChangingTheQuestion() throws {
        let start = Calendar.current.startOfDay(for: Date()).addingTimeInterval(3_600)
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: start))
        let q = try store.snapshot(now: start).question
        let answer = try XCTUnwrap(q.choices.firstIndex(of: q.pitch.note))
        let next = try store.answer(questionID: q.id, index: answer, now: start)
        XCTAssertEqual(next.today, 1)
        let after = try store.snapshot(now: tomorrow)
        XCTAssertEqual(after.today, 0)
        XCTAssertEqual(after.question, next.question)
    }

    func testBadDataIsNeverSilentlyReplaced() throws {
        _ = try store.snapshot()
        let file = folder.appendingPathComponent("widget.v1.json")
        let original = Data("broken".utf8)
        try original.write(to: file)
        XCTAssertThrowsError(try store.snapshot())
        XCTAssertEqual(try Data(contentsOf: file), original)
    }
}
