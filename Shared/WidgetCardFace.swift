import SwiftUI
import WidgetKit

struct WidgetCardFace<Answer: View>: View {
    let item: WidgetNoteSnapshot
    let family: WidgetFamily
    var highlightedIndex: Int? = nil
    let wrapAnswer: (Int, WidgetAnswerKey) -> Answer

    private var question: WidgetNoteQuestion { item.question }

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular:
                HStack(spacing: 4) {
                    staff.frame(maxWidth: .infinity, maxHeight: .infinity)
                    ForEach(question.pair, id: \.self) { index in
                        answer(index, compact: true)
                            .frame(width: 36, height: 44)
                    }
                }
            case .systemSmall:
                VStack(spacing: 4) {
                    HStack(spacing: 2) {
                        staff
                        feedback
                    }
                    answers.frame(height: 90)
                }.padding(9)
            default:
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Text(verbatim: item.title).font(.subheadline.bold()).foregroundStyle(NR.ink)
                        Spacer(minLength: 0)
                        if item.previous != nil { feedback }
                        Text(verbatim: WidgetPracticeText.t("Today") + " " + String(item.today) + " ✓")
                            .font(.caption.bold()).foregroundStyle(NR.green)
                    }.lineLimit(1).minimumScaleFactor(0.7)
                    HStack(spacing: 12) {
                        staff.frame(maxWidth: .infinity)
                        answers.frame(maxWidth: .infinity)
                    }
                }.padding(13)
            }
        }
    }

    private var staff: some View {
        ScorePaper(clef: question.pitch.clef, notes: [question.pitch.note])
            .background(NR.paper, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityHint(WidgetPracticeText.t("Open this question"))
    }

    @ViewBuilder private var feedback: some View {
        if let previous = item.previous {
            HStack(spacing: 2) {
                Image(systemName: previous.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                Text(verbatim: item.label(previous.pitch.note))
            }
            .font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(previous.correct ? NR.green : NR.red)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(WidgetPracticeText.t(previous.correct ? "Correct" : "Previous answer") + " " + item.label(previous.pitch.note))
        } else {
            Text(verbatim: String(item.today) + " ✓").font(.caption.bold()).foregroundStyle(NR.green)
        }
    }

    private var answers: some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) { answer(0); answer(1) }
            HStack(spacing: 5) { answer(2); answer(3) }
        }
    }

    private func answer(_ index: Int, compact: Bool = false) -> some View {
        let text = item.label(question.choices[index])
        return wrapAnswer(index, WidgetAnswerKey(text: text, compact: compact, highlighted: index == highlightedIndex))
    }
}

struct WidgetAnswerKey: View {
    let text: String
    let compact: Bool
    let highlighted: Bool

    private var fill: Color {
        if highlighted { return NR.green }
        return compact ? Color.white : NR.blue
    }

    var body: some View {
        Text(verbatim: text).font(.system(size: compact ? 15 : 18, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.62)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(compact && !highlighted ? NR.blue : Color.white)
            .background(fill, in: RoundedRectangle(cornerRadius: compact ? 8 : 12))
            .contentShape(Rectangle())
    }
}
