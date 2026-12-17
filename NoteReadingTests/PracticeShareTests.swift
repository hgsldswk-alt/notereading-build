import CoreImage
import Foundation
import UIKit
import XCTest
@testable import NoteReading

final class PracticeShareTests: XCTestCase {
    private func example() -> SessionRecord {
        let sequence = [
            StudyPitch(Note(.f, 4, .sharp)), StudyPitch(Note(.f, 4, .sharp)),
            StudyPitch(Note(.g, 2), clef: .bass), StudyPitch(Note(.g, 2), clef: .bass),
            StudyPitch(Note(.g, 2), clef: .bass), StudyPitch(Note(.a, 5, .flat)),
            StudyPitch(Note(.d, 6)), StudyPitch(Note(.d, 6)), StudyPitch(Note(.d, 6)),
            StudyPitch(Note(.d, 6))
        ]
        let attempts = sequence.enumerated().map { pair in
            Attempt(pitch: pair.element, correct: pair.offset == 9, elapsed: Double(pair.offset))
        }
        return SessionRecord(id: UUID(), deckID: "private-student-and-class", date: Date(),
                             attempts: attempts, completed: true)
    }

    func testOnlyThisRoundsTopThreeWrittenPitchesAreShared() throws {
        let record = example()
        let card = PracticeShareCard.result(record, labels: .letters)
        guard case .score(let score) = card else { return XCTFail("Expected a round score") }
        XCTAssertEqual(score.correct, 1)
        XCTAssertEqual(score.total, 10)
        XCTAssertEqual(score.average, 4.5, accuracy: 0.0001)
        XCTAssertEqual(score.misses.map(\.count), [3, 3, 2])
        XCTAssertEqual(score.misses.map(\.label), ["G2", "D6", "F♯4"])
        XCTAssertEqual(score.misses.map(\.pitch.clef), [.bass, .treble, .treble])
        XCTAssertTrue(card.caption.contains("1/10"))
        XCTAssertTrue(card.caption.contains("F♯4"))
        XCTAssertFalse(card.caption.contains("A♭5"))
        XCTAssertFalse(card.caption.contains(record.deckID))
        XCTAssertFalse(card.caption.contains(record.id.uuidString))

        var review = record
        review.attempts = [try XCTUnwrap(record.attempts.last)]
        let perfect = ReadingScore(review, labels: .katakana)
        XCTAssertEqual(perfect.total, 1)
        XCTAssertEqual(perfect.stars, 3)
        XCTAssertTrue(perfect.misses.isEmpty)
    }

    func testBlankUnresolvedAndForeignStoreValuesAreRejected() {
        for value in ["", " ", "$(APP_STORE_ID)", "0", "-3", "+1", "12/3", " 12", "１２", "12.0", "1?campaign=abc"] {
            XCTAssertNil(PracticeShareCard.storeURL(for: value))
        }
        XCTAssertNil(PracticeShareCard.storeURL(for: nil))
        let cards: [PracticeShareCard] = [
            .duel(top: 4, bottom: 5), .milestone(.days(7)), .milestone(.correct(100))
        ]
        XCTAssertTrue(cards[0].caption.contains("4 : 5"))
        XCTAssertTrue(cards[1].caption.contains("7"))
        XCTAssertTrue(cards[2].caption.contains("100"))
        for card in cards {
            XCTAssertTrue(card.caption.contains(ReadingCardText.topic))
            XCTAssertEqual(card.caption.contains("apps.apple.com"), PracticeShareCard.configuredStoreURL != nil)
        }
    }

    func testRenderedCardSizeAndStoreCodeFromInstalledBundleOnly() async throws {
        let record = example()
        try await MainActor.run {
            let cards: [PracticeShareCard] = [
                .result(record, labels: .katakana), .duel(top: 4, bottom: 6),
                .milestone(.correct(500)), .milestone(.days(30))
            ]
            let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                                     options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
            let configuredID = Bundle.main.object(forInfoDictionaryKey: "APP_STORE_ID") as? String
            for card in cards {
                let image = try XCTUnwrap(card.render())
                let bitmap = try XCTUnwrap(image.cgImage)
                XCTAssertEqual(bitmap.width, 1080)
                XCTAssertEqual(bitmap.height, 1350)
                let codes = detector.features(in: CIImage(cgImage: bitmap)).compactMap {
                    ($0 as? CIQRCodeFeature)?.messageString
                }
                if let id = configuredID, !id.isEmpty, id.range(of: #"^[1-9][0-9]*$"#, options: .regularExpression) != nil {
                    let url = "https://apps.apple.com/app/id" + id
                    XCTAssertEqual(codes, [url])
                    XCTAssertTrue(card.caption.contains(url))
                } else {
                    XCTAssertTrue(codes.isEmpty)
                    XCTAssertFalse(card.caption.contains("apps.apple.com"))
                }
            }
        }
    }
}
