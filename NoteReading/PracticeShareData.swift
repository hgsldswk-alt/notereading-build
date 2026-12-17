import Foundation

enum ReadingCardText {
    static func text(_ key: String) -> String {
        NSLocalizedString(key, tableName: "ReadingCards", comment: "")
    }

    static var topic: String { text("#notereading") }

    static func achievement(_ milestone: PracticeMilestone) -> String {
        let key: String
        switch milestone {
        case .correct: key = "%d correct in a row!"
        case .days: key = "%d days of practice in a row!"
        }
        return String(format: text(key), locale: Locale.current, Int32(milestone.value))
    }
}

struct ReadingScore {
    struct Miss: Equatable {
        let pitch: StudyPitch
        let label: String
        let count: Int
        var detail: String { label + " ×\(count)" }
    }

    let correct: Int
    let total: Int
    let average: Double
    let misses: [Miss]

    init(_ record: SessionRecord, labels: ReadingLabels) {
        correct = record.score
        total = record.attempts.count
        average = record.average
        let group = StudyHistory.reviewGroups([record], pendingOnly: false, limit: 3).first
        if let group {
            misses = group.notes.map { pitch in
                Miss(pitch: pitch, label: pitch.note.name(labels), count: group.counts[pitch, default: 0])
            }
        } else {
            misses = []
        }
    }

    var stars: Int { correct * 10 >= total * 9 ? 3 : (correct * 10 >= total * 6 ? 2 : 1) }
    var timeText: String {
        String(format: ReadingCardText.text("%@ s per note"), locale: Locale.current, NR.decimal(average))
    }
}

enum PracticeShareCard {
    case score(ReadingScore)
    case duel(top: Int, bottom: Int)
    case milestone(PracticeMilestone)

    static func result(_ record: SessionRecord, labels: ReadingLabels) -> Self {
        .score(ReadingScore(record, labels: labels))
    }

    static func storeURL(for id: String?) -> URL? {
        guard let id, let number = UInt64(id), number > 0, String(number) == id else { return nil }
        return URL(string: "https://apps.apple.com/app/id" + id)
    }

    static var configuredStoreURL: URL? {
        storeURL(for: Bundle.main.object(forInfoDictionaryKey: "APP_STORE_ID") as? String)
    }

    var heading: String {
        switch self {
        case .score: return ReadingCardText.text("Round results")
        case .duel: return NR.text("Duel")
        case .milestone: return ReadingCardText.text("Milestone")
        }
    }

    var caption: String {
        var lines = [NR.text("Note Reading") + " · " + heading]
        switch self {
        case .score(let score):
            lines.append("\(score.correct)/\(score.total) · " + score.timeText)
            if score.misses.isEmpty {
                lines.append(NR.text("All correct!"))
            } else {
                lines.append(NR.text("Missed notes") + "  " + score.misses.map(\.detail).joined(separator: " · "))
            }
        case .duel(let top, let bottom):
            lines.append(ReadingCardText.text("Top") + " \(top) : \(bottom) " + ReadingCardText.text("Bottom"))
        case .milestone(let value):
            lines.append(ReadingCardText.achievement(value))
        }
        lines.append(ReadingCardText.topic)
        if let url = Self.configuredStoreURL { lines.append(url.absoluteString) }
        return lines.joined(separator: "\n")
    }
}
