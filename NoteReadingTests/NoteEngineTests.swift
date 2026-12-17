import XCTest
@testable import NoteReading

final class NoteEngineTests: XCTestCase {
    func testMiddleCInEveryClef() {
        let c4 = Note(.c, 4)
        XCTAssertEqual(c4.midi, 60)
        XCTAssertEqual(Clef.treble.position(of: c4), -2)
        XCTAssertEqual(Clef.bass.position(of: c4), 10)
        XCTAssertEqual(Clef.alto.position(of: c4), 4)
        XCTAssertEqual(Clef.tenor.position(of: c4), 6)
    }
    func testSixLedgerLinesRoundTrip() {
        for clef in Clef.allCases {
            for position in -12...20 {
                XCTAssertEqual(clef.position(of: clef.note(at: position)), position)
            }
        }
    }
    func testLedgerLines() {
        XCTAssertEqual(Clef.ledgerLines(for: -1), [])
        XCTAssertEqual(Clef.ledgerLines(for: -2), [-2])
        XCTAssertEqual(Clef.ledgerLines(for: -5), [-2, -4])
        XCTAssertEqual(Clef.ledgerLines(for: 9), [])
        XCTAssertEqual(Clef.ledgerLines(for: 20), [10, 12, 14, 16, 18, 20])
    }
    func testOctaveBoundaryAndEnharmonics() {
        XCTAssertEqual(Note(.b, 3, .sharp).midi, 60)
        XCTAssertEqual(Note(.c, 4, .flat).midi, 59)
        XCTAssertTrue(AnswerCheck.samePitchClass(Note(.c, 4, .sharp), midi: Note(.d, 6, .flat).midi))
        XCTAssertFalse(AnswerCheck.exact(Note(.c, 4), midi: 72))
    }
    func testTransposition() {
        XCTAssertEqual(Transposition.bFlat.sounding(Note(.c, 5)), Note(.b, 4, .flat).midi)
        XCTAssertEqual(Transposition.eFlatAlto.sounding(Note(.c, 5)), Note(.e, 4, .flat).midi)
        XCTAssertEqual(Transposition.sopranoRecorder.sounding(Note(.c, 4)), 72)
    }
    func testNoImmediateRepeatAndMissReturnsWithinThree() {
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            var queue = QuestionQueue(pool: (0...8).map { Clef.treble.note(at: $0) })
            let missed = queue.next(using: &rng)!
            queue.missed(missed)
            let following = (0..<3).map { _ in queue.next(using: &rng)! }
            XCTAssertNotEqual(following[0], missed)
            XCTAssertTrue(following.contains(missed))
        }
    }
    func testEveryAnswerMissedStillNeverRepeats() {
        var rng = SystemRandomNumberGenerator()
        var queue = QuestionQueue(pool: (0...4).map { Clef.bass.note(at: $0) })
        var last: Note?
        for _ in 0..<500 {
            let note = queue.next(using: &rng)!
            XCTAssertNotEqual(note, last)
            queue.missed(note); last = note
        }
    }
    func testTinyPools() {
        var rng = SystemRandomNumberGenerator()
        var empty = QuestionQueue(pool: [])
        XCTAssertNil(empty.next(using: &rng))
        var one = QuestionQueue(pool: [Note(.c, 4), Note(.c, 4)])
        XCTAssertEqual(one.next(using: &rng), Note(.c, 4))
        XCTAssertEqual(one.next(using: &rng), Note(.c, 4))
    }
}
