import Foundation

enum Letter: Int, CaseIterable, Codable { case c, d, e, f, g, a, b
    var semitone: Int { [0, 2, 4, 5, 7, 9, 11][rawValue] }
}

enum Accidental: Int, CaseIterable, Codable { case flat = -1, natural = 0, sharp = 1 }

struct Note: Hashable, Codable {
    var letter: Letter
    var octave: Int
    var accidental: Accidental = .natural

    var diatonic: Int { octave * 7 + letter.rawValue }
    var midi: Int { (octave + 1) * 12 + letter.semitone + accidental.rawValue }

    init(_ letter: Letter, _ octave: Int, _ accidental: Accidental = .natural) {
        self.letter = letter; self.octave = octave; self.accidental = accidental
    }
    init(diatonic: Int, accidental: Accidental = .natural) {
        let octave = Int((Double(diatonic) / 7).rounded(.down))
        self.init(Letter(rawValue: diatonic - octave * 7)!, octave, accidental)
    }
}

enum Clef: String, CaseIterable, Codable { case treble, bass, alto, tenor
    var bottomLine: Note {
        switch self {
        case .treble: return Note(.e, 4)
        case .bass: return Note(.g, 2)
        case .alto: return Note(.f, 3)
        case .tenor: return Note(.d, 3)
        }
    }
    func position(of note: Note) -> Int { note.diatonic - bottomLine.diatonic }
    func note(at position: Int, accidental: Accidental = .natural) -> Note {
        Note(diatonic: bottomLine.diatonic + position, accidental: accidental)
    }
    static func ledgerLines(for position: Int) -> [Int] {
        if position <= -2 { return Array(stride(from: -2, through: position, by: -2)) }
        if position >= 10 { return Array(stride(from: 10, through: position, by: 2)) }
        return []
    }
}

enum Transposition: String, CaseIterable, Codable { case concert, bFlat, eFlatAlto, sopranoRecorder
    var semitones: Int {
        switch self {
        case .concert: return 0
        case .bFlat: return -2
        case .eFlatAlto: return -9
        case .sopranoRecorder: return 12
        }
    }
    func sounding(_ written: Note) -> Int { written.midi + semitones }
}

enum AnswerCheck {
    static func samePitchClass(_ note: Note, midi: Int) -> Bool { (note.midi - midi) % 12 == 0 }
    static func exact(_ note: Note, midi: Int) -> Bool { note.midi == midi }
}

struct QuestionQueue {
    let pool: [Note]
    private(set) var last: Note?
    private var retry: [(note: Note, due: Int)] = []
    private var asked = 0

    init(pool: [Note]) {
        var seen = Set<Note>()
        self.pool = pool.filter { seen.insert($0).inserted }
    }

    mutating func next<G: RandomNumberGenerator>(using rng: inout G) -> Note? {
        guard !pool.isEmpty else { return nil }
        asked += 1
        let pick: Note
        if let i = retry.firstIndex(where: { $0.due <= asked && $0.note != last }) {
            pick = retry.remove(at: i).note
        } else {
            let waiting = Set(retry.map(\.note))
            let others = pool.filter { $0 != last }
            pick = others.filter { !waiting.contains($0) }.randomElement(using: &rng)
                ?? others.randomElement(using: &rng) ?? pool[0]
            retry.removeAll { $0.note == pick }
        }
        last = pick
        return pick
    }

    mutating func missed(_ note: Note) {
        guard !retry.contains(where: { $0.note == note }) else { return }
        retry.append((note, asked + 2))
    }
}
