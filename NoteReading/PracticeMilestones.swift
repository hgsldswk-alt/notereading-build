import Foundation

enum PracticeMilestone: Hashable, Identifiable {
    case correct(Int)
    case days(Int)

    var id: Self { self }
    var value: Int {
        switch self {
        case .correct(let count), .days(let count): return count
        }
    }
}

extension StudyHistory {
    func milestones(in round: SessionRecord, calendar: Calendar) -> [PracticeMilestone] {
        guard round.isFinishedRound, !round.attempts.isEmpty else { return [] }
        let previous = sessions.prefix { $0.id != round.id }
        var earned = [PracticeMilestone]()

        var running = Self.trailingCorrect(in: previous)
        for answer in round.attempts {
            running = answer.correct ? running + 1 : 0
            if running == 50 || running == 100 || running == 500 {
                let badge = PracticeMilestone.correct(running)
                if !earned.contains(badge) { earned.append(badge) }
            }
        }

        if let days = Self.practiceDays(at: round.date, before: previous, calendar: calendar) {
            earned.append(.days(days))
        }
        return earned
    }

    private static func trailingCorrect(in previous: ArraySlice<SessionRecord>) -> Int {
        var count = 0
        for session in previous.reversed() where !session.isWidget {
            for attempt in session.attempts.reversed() {
                guard attempt.correct else { return count }
                count += 1
                if count == 500 { return count }
            }
        }
        return count
    }

    private static func practiceDays(at date: Date, before previous: ArraySlice<SessionRecord>,
                                     calendar: Calendar) -> Int? {
        let today = calendar.startOfDay(for: date)
        guard let bound = calendar.date(byAdding: .day, value: -30, to: today) else { return nil }
        let earliest = calendar.startOfDay(for: bound)
        var active = Set<Date>()
        for item in previous where !item.isWidget && !item.attempts.isEmpty && item.date >= earliest {
            let day = calendar.startOfDay(for: item.date)
            if day == today && item.isFinishedRound { return nil }
            if day < today { active.insert(day) }
        }

        var count = 1
        var day = today
        while count <= 30 {
            guard let prior = calendar.date(byAdding: .day, value: -1, to: day) else { return nil }
            day = calendar.startOfDay(for: prior)
            guard active.contains(day) else { break }
            count += 1
        }
        return count == 7 || count == 30 ? count : nil
    }
}
