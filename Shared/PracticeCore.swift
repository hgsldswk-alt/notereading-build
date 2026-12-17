import Foundation

enum ReadingLabels: String, Codable, CaseIterable {
    case letters, solfege, katakana
    var names: [String] {
        switch self {
        case .letters: return ["C", "D", "E", "F", "G", "A", "B"]
        case .solfege: return ["Do", "Re", "Mi", "Fa", "Sol", "La", "Si"]
        case .katakana: return ["ド", "レ", "ミ", "ファ", "ソ", "ラ", "シ"]
        }
    }
}

extension Note {
    var pitchClass: Int { ((midi % 12) + 12) % 12 }
    func name(_ labels: ReadingLabels) -> String {
        let suffix = accidental == .natural ? "" : (accidental == .flat ? "♭" : "♯")
        return labels.names[letter.rawValue] + suffix + String(octave)
    }
}

struct StudyPitch: Codable, Hashable {
    var note: Note
    var clef: Clef
    init(_ note: Note, clef: Clef = .treble) {
        self.note = note
        self.clef = clef
    }
}

enum ResponseMode: String, Codable {
    case piano, names, recorder
}

struct ReviewTrack: Hashable {
    let mode: ResponseMode
    let pattern: RecorderPattern?

    init(_ mode: ResponseMode, pattern: RecorderPattern? = nil) {
        self.mode = mode
        self.pattern = mode == .recorder ? (pattern ?? .german) : nil
    }

    var identifier: String {
        guard let pattern else { return mode.rawValue }
        return mode.rawValue + "." + pattern.rawValue
    }
}

struct StudyDeck: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var pitches: [StudyPitch]
    var mode: ResponseMode = .piano
    var seconds: Int = 0
    var source: Origin = .builtIn
    var reviewPattern: RecorderPattern?
    enum Origin: String, Codable { case builtIn, personal, imported, review }

    static func scale(_ id: String, _ title: String, _ clef: Clef, _ root: Note, _ count: Int,
                      mode: ResponseMode = .piano) -> StudyDeck {
        let pitches = (0..<count).map { StudyPitch(Note(diatonic: root.diatonic + $0), clef: clef) }
        return StudyDeck(id: id, title: title, pitches: pitches, mode: mode)
    }
    static let treble = scale("treble", "Treble basics", .treble, Note(.c, 4), 12)
    static let bass = scale("bass", "Bass basics", .bass, Note(.f, 2), 12)
    static let names = scale("names", "Note names", .treble, Note(.c, 4), 12, mode: .names)
    static let presets: [StudyDeck] = [
        .treble, .bass, .names,
        scale("bassNames", "Bass note names", .bass, Note(.g, 2), 11, mode: .names),
        scale("low", "Lower ledger lines", .treble, Note(.e, 3), 8),
        scale("high", "Upper ledger lines", .treble, Note(.f, 5), 8),
        StudyDeck(id: "black", title: "Sharps and flats", pitches: [
            Note(.c, 4, .sharp), Note(.d, 4, .flat), Note(.d, 4, .sharp), Note(.e, 4, .flat),
            Note(.f, 4, .sharp), Note(.g, 4, .flat), Note(.g, 4, .sharp), Note(.a, 4, .flat),
            Note(.a, 4, .sharp), Note(.b, 4, .flat)
        ].map { StudyPitch($0) }),
        StudyDeck(id: "mixed", title: "Both clefs", pitches: treble.pitches + bass.pitches)
    ]
    static func review(_ notes: [StudyPitch], track: ReviewTrack) -> StudyDeck {
        StudyDeck(id: "review", title: "Missed notes", pitches: notes,
                  mode: track.mode, source: .review, reviewPattern: track.pattern)
    }
    var length: Int { source == .review ? min(10, pitches.count) : 10 }
}

struct Attempt: Codable, Equatable {
    let pitch: StudyPitch
    let correct: Bool
    let elapsed: Double
    var answeredAt: Date?
}

struct SessionRecord: Codable, Identifiable, Equatable {
    let id: UUID
    let deckID: String
    var date: Date
    var attempts: [Attempt] = []
    var completed = false
    var mode: ResponseMode?
    var pattern: RecorderPattern?
    var isWidget: Bool { deckID.hasPrefix("widget:") }
    var isFinishedRound: Bool { completed && !isWidget }
    var track: ReviewTrack {
        if isWidget { return ReviewTrack(.names) }
        if let mode { return ReviewTrack(mode, pattern: pattern) }
        if deckID == "recorder" { return ReviewTrack(.recorder, pattern: pattern) }
        if deckID == "names" || deckID == "bassNames" { return ReviewTrack(.names) }
        return ReviewTrack(.piano)
    }
    var reviewDeck: StudyDeck { .review(missed, track: track) }
    var score: Int { attempts.filter(\.correct).count }
    var average: Double { attempts.reduce(0.0) { $0 + $1.elapsed } / Double(max(attempts.count, 1)) }
    var missed: [StudyPitch] { StudyHistory.reviewGroups([self], pendingOnly: false).first?.notes ?? [] }
}

struct PracticeDay: Identifiable, Equatable {
    let date: Date
    var answers = 0
    var correct = 0
    var id: Date { date }
}

struct StudyHistory: Codable {
    var lastDeckID: String?
    var labels: ReadingLabels?
    var recorder: RecorderPattern?
    var decks: [StudyDeck] = []
    var sessions: [SessionRecord] = []
    var streak = 0
    var bestStreak = 0
    var weekly = WeeklyRounds()

    private static func rankedMistakes(_ counts: [StudyPitch: Int]) -> [StudyPitch] {
        return counts.keys.sorted { lhs, rhs in
            if counts[lhs] != counts[rhs] { return counts[lhs, default: 0] > counts[rhs, default: 0] }
            if lhs.clef != rhs.clef { return lhs.clef.rawValue < rhs.clef.rawValue }
            if lhs.note.diatonic != rhs.note.diatonic { return lhs.note.diatonic < rhs.note.diatonic }
            return lhs.note.accidental.rawValue < rhs.note.accidental.rawValue
        }
    }
    static func reviewGroups(_ records: [SessionRecord], pendingOnly: Bool, limit: Int = 10) -> [ReviewGroup] {
        let grouped = Dictionary(grouping: records, by: \.track)
        var result = [ReviewGroup]()
        for (track, sessions) in grouped {
            var counts = [StudyPitch: Int]()
            var latest = [StudyPitch: (when: Date, missed: Bool)]()
            for record in sessions {
                for item in record.attempts {
                    if !item.correct { counts[item.pitch, default: 0] += 1 }
                    guard pendingOnly, !item.correct || record.deckID == "review" else { continue }
                    let when = item.answeredAt ?? record.date
                    if let prior = latest[item.pitch], prior.when > when { continue }
                    latest[item.pitch] = (when, !item.correct)
                }
            }
            let pitches = rankedMistakes(counts).filter { !pendingOnly || latest[$0]?.missed == true }
            if !pitches.isEmpty && limit > 0 {
                result.append(ReviewGroup(track: track, notes: Array(pitches.prefix(limit)), counts: counts))
            }
        }
        return result.sorted { lhs, rhs in
            if lhs.frequency != rhs.frequency { return lhs.frequency > rhs.frequency }
            return lhs.id < rhs.id
        }
    }

    mutating func inferLegacyModes() {
        for index in sessions.indices where sessions[index].mode == nil {
            let item = sessions[index]
            let custom = decks.first { $0.id == item.deckID }
            let kind = item.isWidget ? ResponseMode.names : (custom?.mode ?? item.track.mode)
            sessions[index].mode = kind
            if kind == .recorder { sessions[index].pattern = item.pattern ?? recorder ?? .german }
        }
    }
    func recent(at now: Date = Date(), calendar: Calendar = .current) -> [SessionRecord] {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        return sessions.compactMap { record -> SessionRecord? in
            if record.attempts.isEmpty {
                return (start...now).contains(record.date) ? record : nil
            }
            let visible = record.attempts.filter { (start...now).contains($0.answeredAt ?? record.date) }
            guard !visible.isEmpty else { return nil }
            var copy = record
            copy.attempts = visible
            if visible.count != record.attempts.count { copy.completed = false }
            if let last = visible.last?.answeredAt { copy.date = last }
            return copy
        }
    }

    static func dailyPractice(_ records: [SessionRecord], at now: Date = Date(),
                              calendar: Calendar = .current) -> [PracticeDay] {
        let today = calendar.startOfDay(for: now)
        var week = (-6...0).compactMap { offset -> PracticeDay? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            return PracticeDay(date: calendar.startOfDay(for: date))
        }
        guard let start = week.first?.date else { return [] }
        let slots = Dictionary(uniqueKeysWithValues: week.indices.map { (week[$0].date, $0) })
        for session in records {
            for attempt in session.attempts {
                let instant = attempt.answeredAt ?? session.date
                guard (start...now).contains(instant),
                      let i = slots[calendar.startOfDay(for: instant)] else { continue }
                week[i].answers += 1
                if attempt.correct { week[i].correct += 1 }
            }
        }
        return week
    }
    mutating func upsert(_ record: SessionRecord) {
        if sessions.last?.id == record.id {
            sessions.removeLast()
        } else if let i = sessions.firstIndex(where: { $0.id == record.id }) {
            sessions.remove(at: i)
        }
        if let last = sessions.last, last.date > record.date,
           let insertion = sessions.firstIndex(where: { $0.date > record.date }) {
            sessions.insert(record, at: insertion)
        } else {
            sessions.append(record)
        }
    }
}

struct ReviewGroup: Identifiable {
    let track: ReviewTrack
    let notes: [StudyPitch]
    let counts: [StudyPitch: Int]
    var deck: StudyDeck { .review(notes, track: track) }
    var id: String { track.identifier }
    var frequency: Int { notes.reduce(0) { $0 + counts[$1, default: 0] } }
}

struct WeeklyRounds: Codable {
    private(set) var week: Date?
    private(set) var used = 0
    static let maximum = 5
    static func monday(_ now: Date, in calendar: Calendar) -> Date {
        let offset = (calendar.component(.weekday, from: now) + 5) % 7
        let day = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: -offset, to: day) ?? day
    }
    mutating func consume(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let start = Self.monday(now, in: calendar)
        if week == nil || start > (week ?? start) {
            week = start
            used = 0
        }
        guard used < Self.maximum else { return false }
        used += 1
        return true
    }
}

struct PracticeRound {
    let deck: StudyDeck
    private(set) var current: StudyPitch
    private(set) var record: SessionRecord
    private(set) var response: Int?
    private(set) var feedback: Bool?
    private let ordered: Bool
    private var waiting: [StudyPitch] = []
    private var pending: [(pitch: StudyPitch, due: Int)] = []

    init?(deck: StudyDeck, ordered: Bool = false, now: Date = Date(), recorder: RecorderPattern = .german) {
        guard let first = deck.pitches.first else { return nil }
        self.deck = deck
        self.ordered = ordered || deck.source == .review
        self.current = first
        let pattern: RecorderPattern? = deck.mode == .recorder ? (deck.reviewPattern ?? recorder) : nil
        self.record = SessionRecord(id: UUID(), deckID: deck.id, date: now, mode: deck.mode, pattern: pattern)
        selectNext()
    }

    private mutating func selectNext() {
        let asked = record.attempts.count
        if ordered {
            current = deck.pitches[asked % deck.pitches.count]
            return
        }
        if let i = pending.firstIndex(where: { $0.due <= asked && $0.pitch != current }) {
            current = pending.remove(at: i).pitch
            let chosen = current
            waiting.removeAll { $0 == chosen }
            return
        }
        if waiting.isEmpty { waiting = deck.pitches.shuffled() }
        let last = record.attempts.last?.pitch
        let reserved = Set(pending.map(\.pitch))
        if let i = waiting.firstIndex(where: { $0 != last && !reserved.contains($0) }) {
            current = waiting.remove(at: i)
        } else {
            current = deck.pitches.first { $0 != last && !reserved.contains($0) }
                ?? deck.pitches.first { $0 != last } ?? current
            let chosen = current
            waiting.removeAll { $0 == chosen }
        }
        let chosen = current
        pending.removeAll { $0.pitch == chosen }
    }

    @discardableResult
    mutating func answer(_ key: Int?, elapsed: Double, at date: Date = Date(), fingering: Note? = nil) -> Bool {
        guard feedback == nil, !record.completed else { return false }
        let keyboardOK = key.map { (0...11).contains($0) && AnswerCheck.samePitchClass(current.note, midi: $0) } ?? false
        let valid = deck.mode == .recorder ? fingering == current.note : keyboardOK
        response = key
        feedback = valid
        record.date = date
        let duration = elapsed.isFinite ? max(0, min(elapsed, 3600)) : 0
        record.attempts.append(Attempt(pitch: current, correct: valid, elapsed: duration, answeredAt: date))
        record.completed = record.attempts.count >= deck.length
        if !valid && !ordered && !pending.contains(where: { $0.pitch == current }) {
            pending.append((current, record.attempts.count + 1))
        }
        return true
    }
    mutating func advance() {
        guard feedback != nil, !record.completed else { return }
        feedback = nil
        response = nil
        selectNext()
    }
}

struct HistoryDisk {
    let file: URL
    func read() throws -> StudyHistory {
        guard FileManager.default.fileExists(atPath: file.path) else { return StudyHistory() }
        var history = try JSONDecoder().decode(StudyHistory.self, from: Data(contentsOf: file))
        history.inferLegacyModes()
        return history
    }
    func write(_ history: StudyHistory) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(history).write(to: file, options: .atomic)
    }
}
