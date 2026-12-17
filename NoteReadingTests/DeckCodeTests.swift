import XCTest
@testable import NoteReading

final class DeckCodeTests: XCTestCase {
    private func deck(_ id: String, _ title: String = "Class 1", source: StudyDeck.Origin = .imported) -> StudyDeck {
        StudyDeck(id: id, title: title, pitches: [StudyPitch(Note(.d, 4)), StudyPitch(Note(.e, 4))], source: source)
    }

    func testOnlyOneShareCodeIsAccepted() throws {
        let code = try DeckCode.encode(deck("a", source: .personal))
        XCTAssertEqual(try DeckCode.oneQR([code]), code)
        XCTAssertThrowsError(try DeckCode.oneQR([]))
        XCTAssertThrowsError(try DeckCode.oneQR([nil]))
        XCTAssertThrowsError(try DeckCode.oneQR([code, code]))
        XCTAssertThrowsError(try DeckCode.oneQR(["https://example.com"]))
    }

    func testImportingSameDeckTwiceKeepsOneCopy() throws {
        let code = try DeckCode.encode(deck("a", source: .personal))
        var history = DeckCode.inserting(try DeckCode.decode(code), into: StudyHistory())
        let firstID = history.lastDeckID
        history = DeckCode.inserting(try DeckCode.decode(code), into: history)
        XCTAssertEqual(history.decks.filter { $0.source == .imported }.count, 1)
        XCTAssertEqual(history.lastDeckID, firstID)
    }

    func testEditingCopyLeavesImportedOriginal() {
        var history = DeckCode.inserting(deck("orig"), into: StudyHistory())
        var copy = deck("orig")
        copy.id = UUID().uuidString
        copy.source = .personal
        copy.title = "Class 1 mine"
        history = DeckCode.inserting(copy, into: history)
        XCTAssertEqual(history.decks.count, 2)
        XCTAssertEqual(history.decks.first { $0.id == "orig" }?.title, "Class 1")
        copy.title = "Class 1 v2"
        history = DeckCode.inserting(copy, into: history)
        XCTAssertEqual(history.decks.count, 2, "saving the copy again replaces it in place")
        XCTAssertEqual(history.decks.first { $0.id == copy.id }?.title, "Class 1 v2")
        XCTAssertEqual(history.lastDeckID, copy.id)
    }

    func testCollidingIDGetsFreshID() {
        var history = DeckCode.inserting(deck("same", "A"), into: StudyHistory())
        history = DeckCode.inserting(deck("same", "B"), into: history)
        XCTAssertEqual(history.decks.count, 2)
        XCTAssertEqual(Set(history.decks.map(\.id)).count, 2)
        XCTAssertEqual(history.decks.last?.title, "B")
        XCTAssertEqual(history.lastDeckID, history.decks.last?.id)
    }

    func testTitleJoinersOnlyInsideWords() throws {
        let teacher = "\u{1F469}\u{200D}\u{1F3EB} Class"
        XCTAssertTrue(DeckCode.validTitle(teacher))
        XCTAssertTrue(DeckCode.validTitle("\u{0645}\u{06CC}\u{200C}\u{062E}\u{0648}\u{0627}\u{0647}\u{0645}"))
        XCTAssertFalse(DeckCode.validTitle("\u{200D}"))
        XCTAssertFalse(DeckCode.validTitle("Class\u{200D}"))
        XCTAssertFalse(DeckCode.validTitle("Class \u{200D}A"))
        XCTAssertFalse(DeckCode.validTitle("Line\nBreak"))
        XCTAssertFalse(DeckCode.validTitle("   "))
        XCTAssertTrue(DeckCode.validTitle(String(repeating: "a", count: 40)))
        XCTAssertFalse(DeckCode.validTitle(String(repeating: "a", count: 41)))
        XCTAssertEqual(try DeckCode.decode(DeckCode.encode(deck("x", teacher, source: .personal))).title, teacher)
    }
}
