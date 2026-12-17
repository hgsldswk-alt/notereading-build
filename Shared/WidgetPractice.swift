import Darwin
import Foundation

struct WidgetNoteQuestion: Equatable, Codable, Identifiable {
    let id: UUID
    let pitch: StudyPitch
    let choices: [Note]
    let pair: [Int]

    init(pitch: StudyPitch) {
        id = UUID()
        self.pitch = pitch
        let answer = pitch.note
        let others = Letter.allCases.filter { $0 != answer.letter }.shuffled().prefix(3)
        let items = ([answer] + others.map { Note($0, answer.octave, answer.accidental) }).shuffled()
        choices = items
        let index = items.firstIndex(of: answer) ?? 0
        pair = [index, (index + Int.random(in: 1...3)) % 4].shuffled()
    }

    var url: URL? { URL(string: "notereading://widget/\(id.uuidString)") }

    static func label(_ note: Note, style: ReadingLabels) -> String {
        let suffix = note.accidental == .natural ? "" : (note.accidental == .flat ? "♭" : "♯")
        return style.names[note.letter.rawValue] + suffix
    }
}

struct WidgetNoteSnapshot: Equatable {
    let deck: StudyDeck
    let question: WidgetNoteQuestion
    let labels: ReadingLabels
    let today: Int
    let previous: Attempt?

    func label(_ note: Note) -> String { WidgetNoteQuestion.label(note, style: labels) }
    var title: String {
        deck.source == .builtIn ? NSLocalizedString(deck.title, tableName: "Practice", comment: "") : deck.title
    }
}

struct WidgetPracticeStore {
    static let kind = "NoteReading.QuickPractice"
    static let appGroup = "group.com.hgsldswk.notereading"
    enum Failure: Error { case unavailable, invalid, stale }

    private let folder: URL?
    init(folder: URL? = nil) {
        self.folder = folder ?? FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroup)?
            .appendingPathComponent("WidgetPractice", isDirectory: true)
    }

    static func questionID(from url: URL) -> UUID? {
        guard url.scheme?.lowercased() == "notereading", url.host?.lowercased() == "widget",
              url.user == nil, url.password == nil, url.port == nil, url.query == nil, url.fragment == nil,
              let id = UUID(uuidString: url.lastPathComponent),
              url.path.lowercased() == "/" + id.uuidString.lowercased() else { return nil }
        return id
    }

    private struct Slot: Codable, Equatable {
        var question: WidgetNoteQuestion
        var retry: StudyPitch?
        var previous: Attempt?
    }

    private struct State: Codable, Equatable {
        var version = 1
        var labels: ReadingLabels?
        var personal: [StudyDeck] = []
        var slots: [String: Slot] = [:]
        var pending: [SessionRecord] = []
        var day: Date?
        var correct = 0
        var library: [StudyDeck] { StudyDeck.presets + personal }
        var displayLabels: ReadingLabels {
            labels ?? (Locale.preferredLanguages.first?.hasPrefix("ja") == true ? .katakana : .letters)
        }

        func snapshot(_ deck: StudyDeck, slot: Slot, now: Date) -> WidgetNoteSnapshot {
            let stillToday = day.map { Calendar.current.isDate($0, inSameDayAs: now) } == true
            return WidgetNoteSnapshot(deck: deck, question: slot.question,
                labels: displayLabels,
                today: stillToday ? correct : 0, previous: slot.previous)
        }
    }

    private func transaction<T>(_ body: (inout State) throws -> T) throws -> T {
        guard let folder else { throw Failure.unavailable }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        let fd = open(folder.appendingPathComponent("practice.lock").path, O_CREAT | O_RDWR, mode_t(S_IRUSR | S_IWUSR))
        guard fd >= 0 else { throw Failure.unavailable }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw Failure.unavailable }
        defer { flock(fd, LOCK_UN) }

        let file = folder.appendingPathComponent("widget.v1.json")
        let old: State
        if FileManager.default.fileExists(atPath: file.path) {
            old = try JSONDecoder().decode(State.self, from: Data(contentsOf: file))
            guard old.version == 1 else { throw Failure.invalid }
            for slot in old.slots.values {
                let q = slot.question
                guard q.choices.count == 4, Set(q.pair).count == 2, q.pair.count == 2,
                      q.pair.allSatisfy({ q.choices.indices.contains($0) }),
                      q.pair.contains(where: { q.choices[$0] == q.pitch.note }),
                      (1...7).contains(q.pitch.note.octave),
                      (-12...20).contains(q.pitch.clef.position(of: q.pitch.note)) else { throw Failure.invalid }
            }
        } else {
            old = State()
        }
        var state = old
        let value = try body(&state)
        if old != state {
            try JSONEncoder().encode(state).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        return value
    }

    func decks() throws -> [StudyDeck] { try transaction { $0.library } }

    func snapshot(deckID: String? = nil, now: Date = Date()) throws -> WidgetNoteSnapshot {
        try transaction { state in
            let deck = state.library.first { $0.id == deckID } ?? .treble
            if state.slots[deck.id] == nil {
                guard let pitch = deck.pitches.randomElement() else { throw Failure.invalid }
                state.slots[deck.id] = Slot(question: WidgetNoteQuestion(pitch: pitch))
            }
            guard let slot = state.slots[deck.id] else { throw Failure.invalid }
            return state.snapshot(deck, slot: slot, now: now)
        }
    }

    func snapshot(questionID: UUID, now: Date = Date()) throws -> WidgetNoteSnapshot {
        try transaction { state in
            guard let (id, slot) = state.slots.first(where: { $0.value.question.id == questionID }),
                  let deck = state.library.first(where: { $0.id == id }) else { throw Failure.stale }
            return state.snapshot(deck, slot: slot, now: now)
        }
    }

    @discardableResult
    func answer(questionID: UUID, index: Int, now: Date = Date()) throws -> WidgetNoteSnapshot {
        try transaction { state in
            guard let (id, slot) = state.slots.first(where: { $0.value.question.id == questionID }),
                  let deck = state.library.first(where: { $0.id == id }) else { throw Failure.stale }
            let question = slot.question
            guard question.choices.indices.contains(index), deck.pitches.contains(question.pitch) else { throw Failure.invalid }
            let valid = AnswerCheck.samePitchClass(question.pitch.note, midi: question.choices[index].midi)
            let attempt = Attempt(pitch: question.pitch, correct: valid, elapsed: 0, answeredAt: now)
            state.pending.append(SessionRecord(id: question.id, deckID: "widget:" + id, date: now,
                                               attempts: [attempt], completed: false))
            if state.day.map({ !Calendar.current.isDate($0, inSameDayAs: now) }) ?? true {
                state.day = now
                state.correct = 0
            }
            if valid { state.correct += 1 }
            let alternatives = deck.pitches.filter { $0 != question.pitch }
            let next = slot.retry.flatMap { alternatives.contains($0) ? $0 : nil }
                ?? alternatives.randomElement() ?? question.pitch
            let fresh = Slot(question: WidgetNoteQuestion(pitch: next),
                             retry: valid ? nil : question.pitch, previous: attempt)
            state.slots[id] = fresh
            return state.snapshot(deck, slot: fresh, now: now)
        }
    }

    @discardableResult
    func sync(history: inout StudyHistory, labels: ReadingLabels, persist: (StudyHistory) throws -> Void) throws -> Bool {
        try transaction { state in
            let custom = history.decks.filter { deck in
                (deck.source == .imported || deck.source == .personal) && deck.mode != .recorder &&
                !deck.pitches.isEmpty && deck.pitches.allSatisfy {
                    ($0.clef == .treble || $0.clef == .bass) && (1...7).contains($0.note.octave)
                    && (-12...20).contains($0.clef.position(of: $0.note))
                }
            }
            let changed = state.personal != custom || state.labels != labels
            if !state.pending.isEmpty {
                var merged = history
                var known = Set(history.sessions.map(\.id))
                for record in state.pending where known.insert(record.id).inserted {
                    let location = merged.sessions.firstIndex(where: { $0.date > record.date }) ?? merged.sessions.endIndex
                    merged.sessions.insert(record, at: location)
                }
                try persist(merged)
                history = merged
                state.pending.removeAll()
            }
            if state.displayLabels != labels {
                state.slots.removeAll()
            } else if state.personal != custom {
                for old in state.personal where !custom.contains(old) { state.slots[old.id] = nil }
            }
            state.labels = labels
            state.personal = custom
            return changed
        }
    }
}
