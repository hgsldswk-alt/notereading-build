#if DEBUG
import SwiftUI
import WidgetKit

private extension WidgetNoteQuestion {
    init() {
        let answer = Note(.g, 4)
        id = UUID()
        pitch = StudyPitch(answer, clef: .treble)
        choices = [Note(.e, 4), answer, Note(.a, 4), Note(.b, 4)]
        pair = [0, 1]
    }
}

struct StoreWidgetPreview: View {
    private let item = WidgetNoteSnapshot(
        deck: .treble, question: WidgetNoteQuestion(),
        labels: Locale.preferredLanguages.first?.hasPrefix("ja") == true ? .katakana : .letters,
        today: 12, previous: nil
    )

    var body: some View {
        VStack(spacing: 40) {
            HStack(spacing: 0) {
                icon(NR.blue)
                Spacer()
                icon(NR.gold)
                Spacer()
                icon(NR.green)
                Spacer()
                icon(NR.coral)
            }
            card(.systemMedium)
                .frame(maxWidth: .infinity)
                .frame(height: 170)
                .background(panel(NR.paper))
            card(.systemSmall)
                .frame(width: 170, height: 170)
                .background(panel(NR.paper))
            card(.accessoryRectangular)
                .frame(width: 170, height: 64)
                .padding(10)
                .background(panel(NR.ink))
        }
        .frame(maxWidth: 364)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(colors: [NR.blue.opacity(0.26), NR.blue.opacity(0.10), NR.paper],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .background(Color.white)
                .ignoresSafeArea()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WidgetPracticeText.t("Read one note"))
        .accessibilityIdentifier("store.widget.preview")
    }

    private func card(_ family: WidgetFamily) -> some View {
        WidgetCardFace(item: item, family: family, highlightedIndex: 1) { _, key in
            key.overlay(alignment: .trailing) {
                if key.highlighted && !key.compact {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.trailing, 8)
                }
            }
        }
    }

    private func panel(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(color)
            .shadow(color: NR.ink.opacity(0.14), radius: 12, y: 6)
    }

    private func icon(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 15, style: .continuous)
            .fill(color.gradient)
            .opacity(0.46)
            .frame(width: 62, height: 62)
    }
}
#endif
