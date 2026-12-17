import AppIntents
import SwiftUI
import WidgetKit

enum NR {
    static let blue = Color(red: 0.169, green: 0.298, blue: 0.608)
    static let ink = Color(red: 0.106, green: 0.165, blue: 0.322)
    static let gold = Color(red: 0.965, green: 0.827, blue: 0.396)
    static let paper = Color(red: 1, green: 0.973, blue: 0.906)
    static let green = Color(red: 0.129, green: 0.478, blue: 0.322)
    static let red = Color(red: 0.74, green: 0.258, blue: 0.16)
    static func text(_ key: String) -> String { NSLocalizedString(key, tableName: "Practice", comment: "") }
}

struct NoteWidgetDeck: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Deck"
    static var defaultQuery = NoteWidgetDeckQuery()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
    init(_ deck: StudyDeck) {
        id = deck.id
        name = deck.source == .builtIn ? NR.text(deck.title) : deck.title
    }
}

struct NoteWidgetDeckQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [NoteWidgetDeck] {
        let library = try WidgetPracticeStore().decks()
        return identifiers.compactMap { id in library.first { $0.id == id }.map(NoteWidgetDeck.init) }
    }

    func suggestedEntities() async throws -> [NoteWidgetDeck] {
        try WidgetPracticeStore().decks().map(NoteWidgetDeck.init)
    }

    func defaultResult() async -> NoteWidgetDeck? { NoteWidgetDeck(.treble) }
}

struct ChoosePracticeDeck: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Choose a deck"
    @Parameter(title: "Deck") var deck: NoteWidgetDeck?
}

struct AnswerWidgetNote: AppIntent {
    static var title: LocalizedStringResource = "Answer a note"
    static var openAppWhenRun = false
    static var isDiscoverable: Bool { false }
    @Parameter(title: "Question") var question: String
    @Parameter(title: "Choice") var choice: Int

    init() {}
    init(id: UUID, index: Int) {
        question = id.uuidString
        choice = index
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        defer { WidgetCenter.shared.reloadTimelines(ofKind: WidgetPracticeStore.kind) }
        guard let id = UUID(uuidString: question) else { return .result(dialog: "Question changed.") }
        do {
            let next = try WidgetPracticeStore().answer(questionID: id, index: choice)
            if next.previous?.correct == true { return .result(dialog: "Correct!") }
            return .result(dialog: "Check the previous note.")
        } catch WidgetPracticeStore.Failure.stale {
            return .result(dialog: "Question changed.")
        } catch {
            return .result(dialog: "Could not save. Try again.")
        }
    }
}

private struct PracticeEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetNoteSnapshot?
}

private struct PracticeProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PracticeEntry {
        let labels: ReadingLabels = Locale.preferredLanguages.first?.hasPrefix("ja") == true ? .katakana : .letters
        let sample = WidgetNoteQuestion(pitch: StudyPitch(Note(.g, 4)))
        return PracticeEntry(date: Date(), snapshot: WidgetNoteSnapshot(deck: .treble, question: sample,
            labels: labels, today: 12, previous: nil))
    }

    func snapshot(for configuration: ChoosePracticeDeck, in context: Context) async -> PracticeEntry {
        if context.isPreview { return placeholder(in: context) }
        let now = Date()
        let item = try? WidgetPracticeStore().snapshot(deckID: configuration.deck?.id, now: now)
        return PracticeEntry(date: now, snapshot: item)
    }

    func timeline(for configuration: ChoosePracticeDeck, in context: Context) async -> Timeline<PracticeEntry> {
        let entry = await snapshot(for: configuration, in: context)
        let retry = entry.date.addingTimeInterval(300)
        let tomorrow = Calendar.current.dateInterval(of: .day, for: entry.date)?.end ?? retry
        return Timeline(entries: [entry], policy: .after(entry.snapshot == nil ? retry : tomorrow))
    }
}

private struct NotePracticeCard: View {
    @Environment(\.widgetFamily) private var family
    let item: WidgetNoteSnapshot
    private var question: WidgetNoteQuestion { item.question }

    var body: some View {
        WidgetCardFace(item: item, family: family) { index, key in
            Button(intent: AnswerWidgetNote(id: question.id, index: index)) {
                key
            }
            .buttonStyle(.plain)
            .accessibilityLabel(key.text)
            .accessibilityIdentifier("widget.answer.\(index)")
        }
        .widgetURL(question.url)
    }
}

@main
struct NoteReadingWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetPracticeStore.kind, intent: ChoosePracticeDeck.self,
                               provider: PracticeProvider()) { entry in
            Group {
                if let item = entry.snapshot {
                    NotePracticeCard(item: item)
                } else {
                    Label(WidgetPracticeText.t("Open Note Reading"), systemImage: "music.note")
                        .font(.caption.bold()).foregroundStyle(NR.ink).padding(6)
                }
            }
            .containerBackground(NR.paper, for: .widget)
        }
        .configurationDisplayName(WidgetPracticeText.t("Read one note"))
        .description(WidgetPracticeText.t("Choose a deck and tap a note name."))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}
