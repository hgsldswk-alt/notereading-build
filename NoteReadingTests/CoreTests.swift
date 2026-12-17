import XCTest
@testable import NoteReading

final class CoreTests: XCTestCase {
    func testTenAnswersMissReviewAndPersistence() throws {
        let time = Date(timeIntervalSince1970: 1_800_000_000)
        var round = try XCTUnwrap(PracticeRound(deck: .treble, ordered: true, now: time))
        var history = StudyHistory()
        let answers = [2, 2, 4, 5, 7, 9, 11, 0, 2, 4]
        for answer in answers {
            XCTAssertTrue(round.answer(answer, elapsed: 1.5, at: time))
            XCTAssertFalse(round.answer(answer, elapsed: 2, at: time))
            history.upsert(round.record)
            round.advance()
        }
        XCTAssertTrue(round.record.completed)
        XCTAssertEqual(round.record.score, 9)
        XCTAssertEqual(round.record.missed, [StudyPitch(Note(.c, 4))])
        XCTAssertEqual(round.record.average, 1.5, accuracy: 0.01)
        XCTAssertEqual(history.sessions.count, 1)
        XCTAssertEqual(StudyHistory.reviewGroups(history.sessions, pendingOnly: true).first?.notes, round.record.missed)
        var review = try XCTUnwrap(PracticeRound(deck: round.record.reviewDeck, now: time))
        XCTAssertTrue(review.answer(0, elapsed: 0.7, at: time))
        XCTAssertTrue(review.record.completed)
        XCTAssertEqual(review.record.score, 1)
        XCTAssertTrue(review.record.missed.isEmpty)
        history.upsert(review.record)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = HistoryDisk(file: file)
        try store.write(history)
        let restored = try store.read()
        XCTAssertEqual(history.sessions, restored.sessions)
        XCTAssertEqual(StudyHistory.reviewGroups(restored.sessions, pendingOnly: false).first?.notes, [StudyPitch(Note(.c, 4))])
        XCTAssertTrue(StudyHistory.reviewGroups(restored.sessions, pendingOnly: true).isEmpty)
    }

    func testNeverSavesCorrectedAsNewFailure() throws {
        var round = try XCTUnwrap(PracticeRound(deck: .treble))
        let pitch = round.current
        XCTAssertTrue(round.answer(nil, elapsed: .infinity))
        XCTAssertEqual(round.feedback, false)
        XCTAssertEqual(round.record.attempts[0].elapsed, 0)
        round.advance()
        XCTAssertNotEqual(pitch, round.current)
        XCTAssertTrue(round.answer(round.current.note.pitchClass, elapsed: 1))
        round.advance()
        XCTAssertEqual(pitch, round.current)
        XCTAssertEqual(round.record.missed, [pitch])
    }

    func testReviewKeepsClefsDistinct() throws {
        let one = StudyPitch(Note(.c, 4)), two = StudyPitch(Note(.c, 4), clef: .bass)
        var round = try XCTUnwrap(PracticeRound(deck: .review([one, two], track: ReviewTrack(.piano))))
        XCTAssertEqual(round.current, one)
        XCTAssertTrue(round.answer(0, elapsed: 2))
        round.advance()
        XCTAssertEqual(round.current, two)
        XCTAssertTrue(round.answer(3, elapsed: 1))
        XCTAssertEqual(round.record.missed, [two])
        XCTAssertNil(PracticeRound(deck: .review([], track: ReviewTrack(.piano))))
    }

    func testRecorderNaturalFingeringsAndDistinctChoices() throws {
        let german = ["01234567", "0123456", "012345", "01234", "0123", "012", "01", "02", "2"]
        for style in RecorderPattern.allCases {
            for (i, pitch) in RecorderPattern.deck.pitches.enumerated() {
                let name = style == .baroque && i == 3 ? "0123467" : german[i]
                let expected = Set(name.compactMap { Int(String($0)) })
                XCTAssertEqual(style.closed(pitch.note), expected)
                for number in 1...10 {
                    let choices = RecorderPattern.choices(for: pitch.note, question: number)
                    XCTAssertEqual(Set(choices.compactMap { style.closed($0) }).count, 4)
                    XCTAssertTrue(choices.contains(pitch.note))
                }
            }
            XCTAssertNil(style.closed(Note(.f, 4, .sharp)))
            XCTAssertNil(style.closed(Note(.e, 5)))
        }
        var round = try XCTUnwrap(PracticeRound(deck: RecorderPattern.deck, ordered: true))
        XCTAssertTrue(round.answer(72, elapsed: 1, fingering: Note(.c, 5)))
        XCTAssertEqual(round.feedback, false)
    }

    func testRecorderReviewRequiresTheOriginalFingeringSystem() throws {
        let f = StudyPitch(Note(.f, 4))
        let track = ReviewTrack(.recorder, pattern: .baroque)
        var lesson = RecorderPattern.deck
        lesson.pitches = [f]
        var first = try XCTUnwrap(PracticeRound(deck: lesson, recorder: .baroque))
        XCTAssertTrue(first.answer(64, elapsed: 1, fingering: Note(.e, 4)))
        XCTAssertEqual(first.feedback, false)
        XCTAssertEqual(first.record.reviewDeck.mode, .recorder)
        XCTAssertEqual(first.record.reviewDeck.reviewPattern, .baroque)
        var sessions = [first.record]

        var keyOnly = try XCTUnwrap(PracticeRound(deck: first.record.reviewDeck, recorder: .german))
        XCTAssertEqual(keyOnly.record.pattern, .baroque)
        XCTAssertTrue(keyOnly.answer(5, elapsed: 1))
        XCTAssertEqual(keyOnly.feedback, false)
        sessions.append(keyOnly.record)

        for other in [ReviewTrack(.piano), ReviewTrack(.names), ReviewTrack(.recorder, pattern: .german)] {
            var review = try XCTUnwrap(PracticeRound(deck: .review([f], track: other)))
            if other.mode == .recorder {
                XCTAssertTrue(review.answer(f.note.midi, elapsed: 1, fingering: f.note))
            } else {
                XCTAssertTrue(review.answer(f.note.pitchClass, elapsed: 1))
            }
            XCTAssertEqual(review.feedback, true)
            sessions.append(review.record)
            XCTAssertEqual(StudyHistory.reviewGroups(sessions, pendingOnly: true).map(\.track), [track])
        }

        let group = try XCTUnwrap(StudyHistory.reviewGroups(sessions, pendingOnly: true).first)
        XCTAssertEqual(group.notes, [f])
        XCTAssertEqual(group.counts[f], 2)
        var matching = try XCTUnwrap(PracticeRound(deck: group.deck, recorder: .german))
        XCTAssertEqual(matching.record.track, track)
        XCTAssertTrue(matching.answer(f.note.midi, elapsed: 1, fingering: f.note))
        XCTAssertEqual(matching.feedback, true)
        sessions.append(matching.record)
        XCTAssertTrue(StudyHistory.reviewGroups(sessions, pendingOnly: true).isEmpty)
        XCTAssertEqual(StudyHistory.reviewGroups(sessions, pendingOnly: false).first?.notes, [f])
    }

    func testReviewSeparatesModesClefsAndOctaves() throws {
        let c = StudyPitch(Note(.c, 4))
        let bass = StudyPitch(Note(.c, 4), clef: .bass)
        let high = StudyPitch(Note(.c, 5))
        let pitches = [c, bass, high]
        let piano = SessionRecord(id: UUID(), deckID: "mixed", date: Date(),
                                  attempts: pitches.map { Attempt(pitch: $0, correct: false, elapsed: 1) },
                                  mode: .piano)
        let names = SessionRecord(id: UUID(), deckID: "names", date: Date(),
                                  attempts: [Attempt(pitch: c, correct: false, elapsed: 1)], mode: .names)
        var review = try XCTUnwrap(PracticeRound(deck: .review([c], track: ReviewTrack(.piano))))
        XCTAssertTrue(review.answer(0, elapsed: 1))
        let groups = StudyHistory.reviewGroups([piano, names, review.record], pendingOnly: true)
        XCTAssertEqual(groups.count, 2)
        let otherKeys = try XCTUnwrap(groups.first { $0.track.mode == .piano })
        XCTAssertEqual(Set(otherKeys.notes), Set([bass, high]))
        let otherMode = try XCTUnwrap(groups.first { $0.track.mode == .names })
        XCTAssertEqual(otherMode.notes, [c])
        XCTAssertEqual(otherMode.deck.mode, .names)
        XCTAssertEqual(otherMode.counts[c], 1)
    }

    func testLegacySessionsRecoverModesWithoutClearingRecorderMistakes() throws {
        let pitch = StudyPitch(Note(.f, 4))
        let miss = Attempt(pitch: pitch, correct: false, elapsed: 1)
        let hit = Attempt(pitch: pitch, correct: true, elapsed: 1)
        var history = StudyHistory()
        history.recorder = .baroque
        history.decks = [StudyDeck(id: "custom", title: "Custom", pitches: [pitch], mode: .names, source: .personal)]
        history.sessions = [
            SessionRecord(id: UUID(), deckID: "recorder", date: Date(), attempts: [miss]),
            SessionRecord(id: UUID(), deckID: "treble", date: Date(), attempts: [miss]),
            SessionRecord(id: UUID(), deckID: "custom", date: Date(), attempts: [miss]),
            SessionRecord(id: UUID(), deckID: "review", date: Date(), attempts: [hit], completed: true)
        ]
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let disk = HistoryDisk(file: file)
        try disk.write(history)
        let original = try JSONDecoder().decode(StudyHistory.self, from: Data(contentsOf: file))
        XCTAssertTrue(original.sessions.allSatisfy { $0.mode == nil && $0.pattern == nil })
        var restored = try disk.read()
        XCTAssertEqual(restored.sessions.map(\.id), history.sessions.map(\.id))
        XCTAssertEqual(restored.sessions.map(\.track), [
            ReviewTrack(.recorder, pattern: .baroque), ReviewTrack(.piano), ReviewTrack(.names), ReviewTrack(.piano)
        ])
        restored.recorder = .german
        restored.decks = []
        try disk.write(restored)
        let next = try disk.read()
        XCTAssertEqual(next.sessions, restored.sessions)
        let pending = StudyHistory.reviewGroups(next.sessions, pendingOnly: true)
        XCTAssertEqual(Set(pending.map(\.track)), Set([ReviewTrack(.recorder, pattern: .baroque), ReviewTrack(.names)]))
    }

    func testWidgetAnswerIsNotACompletedPianoRound() throws {
        let c = StudyPitch(Note(.c, 4))
        let widget = SessionRecord(id: UUID(), deckID: "widget:treble", date: Date(),
                                   attempts: [Attempt(pitch: c, correct: false, elapsed: 0)], completed: true)
        XCTAssertTrue(widget.isWidget)
        XCTAssertFalse(widget.isFinishedRound)
        XCTAssertEqual(widget.track.mode, .names)
        var keys = try XCTUnwrap(PracticeRound(deck: .review([c], track: ReviewTrack(.piano))))
        XCTAssertTrue(keys.answer(0, elapsed: 1))
        XCTAssertTrue(keys.record.isFinishedRound)
        let pending = StudyHistory.reviewGroups([widget, keys.record], pendingOnly: true)
        XCTAssertEqual(pending.map(\.track), [ReviewTrack(.names)])
        var names = try XCTUnwrap(PracticeRound(deck: widget.reviewDeck))
        XCTAssertEqual(names.deck.mode, .names)
        XCTAssertTrue(names.answer(0, elapsed: 1))
        XCTAssertTrue(StudyHistory.reviewGroups([widget, keys.record, names.record], pendingOnly: true).isEmpty)
    }

    func testWidgetNameReviewsOfferExactlyOneCorrectKeyForEveryAccidental() throws {
        for sign in Accidental.allCases {
            for letter in Letter.allCases {
                let note = Note(letter, 4, sign)
                let pitch = StudyPitch(note)
                let widget = SessionRecord(id: UUID(), deckID: "widget:black", date: Date(),
                                           attempts: [Attempt(pitch: pitch, correct: false, elapsed: 0)])
                var review = try XCTUnwrap(PracticeRound(deck: widget.reviewDeck))
                XCTAssertEqual(review.deck.mode, .names)
                let options = review.noteNameChoices
                XCTAssertEqual(options.count, 7)
                XCTAssertEqual(Set(options.map(\.pitchClass)).count, 7)
                XCTAssertTrue(options.allSatisfy { $0.accidental == sign })
                let choice = try XCTUnwrap(options.first { $0.pitchClass == note.pitchClass })
                XCTAssertEqual(choice, note)
                for style in ReadingLabels.allCases {
                    let suffix = sign == .natural ? "" : (sign == .flat ? "♭" : "♯")
                    XCTAssertEqual(WidgetNoteQuestion.label(choice, style: style), style.names[letter.rawValue] + suffix)
                }
                XCTAssertTrue(review.answer(choice.pitchClass, elapsed: 1))
                XCTAssertEqual(review.feedback, true)
                XCTAssertTrue(StudyHistory.reviewGroups([widget, review.record], pendingOnly: true).isEmpty)
            }
        }
    }

    func testWidgetMistakesInterleavedWithTwoDifferentReviewAnswers() throws {
        let c = StudyPitch(Note(.c, 4)), d = StudyPitch(Note(.d, 4))
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var history = StudyHistory()
        var practice = try XCTUnwrap(PracticeRound(deck: .review([c, d], track: ReviewTrack(.names)), now: start))
        XCTAssertTrue(practice.answer(0, elapsed: 1, at: start.addingTimeInterval(1)))
        history.upsert(practice.record)
        practice.advance()
        for (index, pitch) in [c, d].enumerated() {
            let when = start.addingTimeInterval(Double(index + 2))
            let miss = Attempt(pitch: pitch, correct: false, elapsed: 0, answeredAt: when)
            history.upsert(SessionRecord(id: UUID(), deckID: "widget:treble", date: when, attempts: [miss]))
        }
        XCTAssertTrue(practice.answer(2, elapsed: 1, at: start.addingTimeInterval(4)))
        history.upsert(practice.record)
        XCTAssertEqual(history.sessions.count, 3)
        XCTAssertEqual(history.sessions.last?.id, practice.record.id)
        let saved = try JSONEncoder().encode(history)
        let restored = try JSONDecoder().decode(StudyHistory.self, from: saved)
        for records in [restored.sessions, Array(restored.sessions.reversed())] {
            let queue = StudyHistory.reviewGroups(records, pendingOnly: true)
            XCTAssertEqual(queue.count, 1)
            XCTAssertEqual(queue.first?.notes, [c])
            XCTAssertEqual(StudyHistory.reviewGroups(records, pendingOnly: false).first?.notes, [c, d])
        }
    }

    func testMondayResetAndRollback() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let monday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 14)))
        let sunday = monday.addingTimeInterval(-1)
        var quota = WeeklyRounds()
        for _ in 0..<5 { XCTAssertTrue(quota.consume(now: sunday, calendar: calendar)) }
        XCTAssertFalse(quota.consume(now: sunday, calendar: calendar))
        XCTAssertTrue(quota.consume(now: monday, calendar: calendar))
        XCTAssertEqual(quota.used, 1)
        XCTAssertTrue(quota.consume(now: sunday, calendar: calendar))
        XCTAssertEqual(quota.used, 2)
        XCTAssertTrue(quota.consume(now: monday, calendar: calendar))
        XCTAssertEqual(quota.used, 3)
    }

    func testSevenDayWindowAndUnreadableFile() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        var history = StudyHistory()
        for i in 0...7 {
            let day = try XCTUnwrap(calendar.date(byAdding: .day, value: -i, to: today))
            history.upsert(SessionRecord(id: UUID(), deckID: "treble", date: day))
        }
        XCTAssertEqual(history.recent(at: today, calendar: calendar).count, 7)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let bytes = Data("invalid".utf8)
        try bytes.write(to: file)
        XCTAssertThrowsError(try HistoryDisk(file: file).read())
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }

    func testImportUntrustedDecks() throws {
        var original = StudyDeck.treble
        original.seconds = 10
        original.title = "水曜日の練習"
        let draft = try DeckCode.decode(DeckCode.encode(original))
        XCTAssertEqual(draft.pitches, original.pitches)
        XCTAssertEqual(draft.seconds, original.seconds)
        XCTAssertEqual(draft.source, .imported)
        XCTAssertNotEqual(draft.id, original.id)
        XCTAssertThrowsError(try DeckCode.decode("SF1:not-a-valid-code"))
        XCTAssertThrowsError(try DeckCode.decode("SF1:" + String(repeating: "B", count: 10_000)))
        original.pitches = [StudyPitch(Note(.f, Int.max))]
        XCTAssertThrowsError(try DeckCode.decode(DeckCode.encode(original)))
        original.pitches = []
        XCTAssertThrowsError(try DeckCode.decode(DeckCode.encode(original)))
    }

    func testEveryBuiltinNoteCanBeAnswered() throws {
        for deck in StudyDeck.presets {
            var round = try XCTUnwrap(PracticeRound(deck: deck))
            for _ in 0..<10 {
                let answer = round.current.note.pitchClass
                XCTAssertTrue(round.answer(answer, elapsed: 0.2))
                round.advance()
            }
            XCTAssertEqual(round.record.score, 10)
            XCTAssertTrue(round.record.completed)
        }
    }
}
