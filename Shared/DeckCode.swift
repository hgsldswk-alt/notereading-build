import Foundation

enum DeckCode {
    enum Problem: Error { case invalid }
    static let prefix = "SF1:"
    private struct Packet: Codable {
        let title: String
        let pitches: [StudyPitch]
        let mode: ResponseMode
        let seconds: Int
    }
    static func validTitle(_ title: String) -> Bool {
        let scalars = Array(title.unicodeScalars)
        guard (1...40).contains(title.count), title.utf8.count <= 160 else { return false }
        for (i, s) in scalars.enumerated() {
            if s.value == 0x200D || s.value == 0x200C {
                guard i > 0, i + 1 < scalars.count,
                      !CharacterSet.whitespacesAndNewlines.contains(scalars[i-1]),
                      !CharacterSet.whitespacesAndNewlines.contains(scalars[i+1]),
                      scalars[i-1].properties.generalCategory != .format,
                      scalars[i+1].properties.generalCategory != .format else { return false }
            } else if CharacterSet.controlCharacters.contains(s) ||
                        CharacterSet.newlines.contains(s) || s.properties.generalCategory == .format {
                return false
            }
        }
        return scalars.contains { !$0.properties.isDefaultIgnorableCodePoint &&
            !CharacterSet.whitespacesAndNewlines.contains($0) }
    }
    static func oneQR(_ payloads: [String?]) throws -> String {
        guard payloads.count == 1, let code = payloads[0], code.hasPrefix(prefix) else { throw Problem.invalid }
        return code
    }
    static func existing(_ deck: StudyDeck, in decks: [StudyDeck]) -> StudyDeck? {
        decks.first {
            $0.source == .imported && $0.title == deck.title && $0.pitches == deck.pitches &&
            $0.mode == deck.mode && $0.seconds == deck.seconds
        }
    }
    static func inserting(_ deck: StudyDeck, into history: StudyHistory) -> StudyHistory {
        var next = history
        if deck.source == .imported, let prior = existing(deck, in: next.decks) {
            next.lastDeckID = prior.id
        } else if deck.source == .personal,
                  let index = next.decks.firstIndex(where: { $0.id == deck.id && $0.source == .personal }) {
            next.decks[index] = deck
            next.lastDeckID = deck.id
        } else {
            var safe = deck
            if next.decks.contains(where: { $0.id == deck.id }) { safe.id = UUID().uuidString }
            next.decks.append(safe)
            next.lastDeckID = safe.id
        }
        return next
    }
    static func encode(_ deck: StudyDeck) throws -> String {
        let data = try JSONEncoder().encode(Packet(title: deck.title, pitches: deck.pitches, mode: deck.mode, seconds: deck.seconds))
        let code = prefix + data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        guard code.utf8.count <= 2300 else { throw Problem.invalid }
        _ = try decode(code)
        return code
    }
    static func decode(_ text: String) throws -> StudyDeck {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.hasPrefix(prefix), value.utf8.count <= 2300 else { throw Problem.invalid }
        var body = String(value.dropFirst(prefix.count))
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        body += String(repeating: "=", count: (4 - body.count % 4) % 4)
        guard let data = Data(base64Encoded: body) else { throw Problem.invalid }
        let packet = try JSONDecoder().decode(Packet.self, from: data)
        let title = packet.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard validTitle(title),
              (1...16).contains(packet.pitches.count), Set(packet.pitches).count == packet.pitches.count,
              [0, 5, 10, 15].contains(packet.seconds), packet.mode != .recorder else { throw Problem.invalid }
        for pitch in packet.pitches {
            guard (1...7).contains(pitch.note.octave), [.treble, .bass].contains(pitch.clef),
                  (-12...20).contains(pitch.clef.position(of: pitch.note)) else { throw Problem.invalid }
            if packet.mode == .names && pitch.note.accidental != .natural { throw Problem.invalid }
        }
        return StudyDeck(id: UUID().uuidString, title: title, pitches: packet.pitches, mode: packet.mode,
                         seconds: packet.seconds, source: .imported)
    }
}
