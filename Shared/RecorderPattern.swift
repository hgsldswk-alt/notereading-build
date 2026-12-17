import Foundation

enum RecorderPattern: String, Codable, CaseIterable {
    case german, baroque

    func closed(_ note: Note) -> Set<Int>? {
        guard note.accidental == .natural else { return nil }
        let offset = note.diatonic - Note(.c, 4).diatonic
        switch offset {
        case 0: return Set(0...7)
        case 1: return Set(0...6)
        case 2: return Set(0...5)
        case 3: return self == .german ? [0,1,2,3,4] : [0,1,2,3,4,6,7]
        case 4: return [0,1,2,3]
        case 5: return [0,1,2]
        case 6: return [0,1]
        case 7: return [0,2]
        case 8: return [2]
        default: return nil
        }
    }
    static let deck = StudyDeck.scale("recorder", "Soprano recorder", .treble, Note(.c, 4), 9, mode: .recorder)

    static func choices(for note: Note, question: Int) -> [Note] {
        let pool = deck.pitches.map(\.note)
        guard let start = pool.firstIndex(of: note) else { return [] }
        let slot = (start + question * 3) % 4
        return (0..<4).map { pool[(start + $0 - slot + pool.count) % pool.count] }
    }
}
