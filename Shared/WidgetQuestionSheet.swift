import SwiftUI
import WidgetKit

enum WidgetPracticeText {
    static func t(_ key: String) -> String {
        NSLocalizedString(key, tableName: "WidgetPractice", comment: "")
    }
}

struct WidgetQuestionSheet: View {
    let questionID: UUID
    let didSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var snapshot: WidgetNoteSnapshot?
    @State private var stale = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if stale {
                    Label(WidgetPracticeText.t("Question changed."), systemImage: "arrow.clockwise")
                    Text(WidgetPracticeText.t("Return to the widget for the current question."))
                        .multilineTextAlignment(.center)
                } else if let current = snapshot {
                    Text(verbatim: current.title).font(.title3.bold())
                    ScorePaper(clef: current.question.pitch.clef, notes: [current.question.pitch.note])
                        .frame(maxHeight: 210).background(NR.paper, in: RoundedRectangle(cornerRadius: 20))
                    HStack(spacing: 15) {
                        ForEach(current.question.pair, id: \.self) { index in
                            Button {
                                submit(current.question.id, index: index)
                            } label: {
                                Text(verbatim: current.label(current.question.choices[index]))
                                    .font(.title.bold()).frame(maxWidth: .infinity, minHeight: 68)
                                    .foregroundStyle(.white).background(NR.blue, in: RoundedRectangle(cornerRadius: 16))
                            }.buttonStyle(.plain).accessibilityIdentifier("widgetSheet.answer.\(index)")
                        }
                    }
                    if let previous = current.previous {
                        let caption = WidgetPracticeText.t(previous.correct ? "Correct" : "Previous answer")
                        Label(caption + " · " + current.label(previous.pitch.note),
                              systemImage: previous.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(previous.correct ? NR.green : NR.red).font(.headline)
                    }
                } else if !failed {
                    ProgressView()
                }
                if failed {
                    Text(WidgetPracticeText.t("Could not save. Try again.")).foregroundStyle(NR.red)
                    if snapshot == nil {
                        Button(WidgetPracticeText.t("Try again")) { load() }
                    }
                }
            }
            .padding(22)
            .frame(maxWidth: 480)
            .foregroundStyle(NR.ink)
            .navigationTitle(WidgetPracticeText.t("Read one note"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(WidgetPracticeText.t("Done")) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.light)
        .task(id: questionID) { load() }
    }

    private func load() {
        snapshot = nil
        failed = false
        stale = false
        do {
            snapshot = try WidgetPracticeStore().snapshot(questionID: questionID)
        } catch WidgetPracticeStore.Failure.stale {
            stale = true
        } catch {
            failed = true
        }
    }

    private func submit(_ id: UUID, index: Int) {
        guard id == snapshot?.question.id else { return }
        failed = false
        do {
            snapshot = try WidgetPracticeStore().answer(questionID: id, index: index)
            didSave()
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetPracticeStore.kind)
        } catch WidgetPracticeStore.Failure.stale {
            stale = true
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetPracticeStore.kind)
        } catch {
            failed = true
        }
    }
}
