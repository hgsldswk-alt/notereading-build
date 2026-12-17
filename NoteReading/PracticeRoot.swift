import SwiftUI
import Charts
import StoreKit

struct LessonRow: View {
    let title: String
    let detail: String
    var icon = "music.note"
    var color = NR.blue
    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: icon).font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white).frame(width: 45, height: 45)
                .background(color, in: RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(NR.ink)
                Text(detail).font(.subheadline).foregroundStyle(NR.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(NR.muted)
        }.paperCard()
    }
}

struct WelcomeScreen: View {
    @EnvironmentObject private var model: PracticeModel
    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 13) {
                    Image("hello").resizable().scaledToFit()
                        .frame(height: min(250, max(105, geo.size.height * 0.31)))
                    Text(NR.text("What are you learning?"))
                        .font(.system(size: 25, weight: .bold, design: .rounded)).multilineTextAlignment(.center)
                        .padding(.bottom, 5)
                    Button { model.start(.treble) } label: {
                        LessonRow(title: NR.text("Piano / keyboard"), detail: NR.text("Read a note and tap its key"), icon: "pianokeys")
                    }.accessibilityIdentifier("onboarding.piano")
                    Button { model.start(RecorderPattern.deck) } label: {
                        LessonRow(title: NR.text("Recorder"), detail: NR.text("Choose a fingering"), icon: "circle.grid.2x2", color: NR.coral)
                    }.accessibilityIdentifier("onboarding.recorder")
                    Button { model.start(.names) } label: {
                        LessonRow(title: NR.text("Wind instruments"), detail: NR.text("Choose the written note name"), icon: "wind", color: NR.green)
                    }.accessibilityIdentifier("onboarding.wind")
                    Text(NR.text("You can switch at any time")).font(.footnote).foregroundStyle(NR.muted)
                }
                .buttonStyle(.plain)
                .padding(20).frame(maxWidth: 560, minHeight: geo.size.height).frame(maxWidth: .infinity)
            }
        }
    }
}

struct PracticeRoot: View {
    @EnvironmentObject private var model: PracticeModel
    private let titles = ["Practice", "Decks", "History", "Duel"]
    private let icons = ["music.note", "rectangle.stack", "chart.bar", "person.2"]
    var body: some View {
        VStack(spacing: 0) {
            if !model.progressSaved {
                Text(NR.text("Not saved")).font(.caption.bold()).foregroundStyle(NR.red)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    let index = PracticeModel.Tab.allCases.firstIndex(of: model.tab) ?? 0
                    HStack {
                        Text(NR.text(titles[index])).font(.largeTitle.bold())
                        Spacer()
                        RoundButton(icon: "gearshape", title: "Settings") { model.settings = true }
                            .accessibilityIdentifier("home.settings")
                    }
                    switch model.tab {
                    case .practice: PracticeHome()
                    case .history: HistoryView()
                    case .decks: DecksView()
                    case .duel: DuelIntro()
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28)
                .frame(maxWidth: 670).frame(maxWidth: .infinity)
            }
            .id(model.tab)
            HStack {
                ForEach(PracticeModel.Tab.allCases, id: \.self) { item in
                    let i = PracticeModel.Tab.allCases.firstIndex(of: item) ?? 0
                    Button { model.tab = item } label: {
                        VStack(spacing: 4) {
                            Image(systemName: icons[i]).font(.system(size: 20, weight: .semibold))
                            Text(NR.text(titles[i])).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.65)
                        }
                        .foregroundStyle(model.tab == item ? NR.blue : NR.muted)
                        .frame(maxWidth: .infinity, minHeight: 55).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("tab." + item.rawValue)
                }
            }.padding(.horizontal, 9).padding(.vertical, 4).background(.white)
        }
        .buttonStyle(.plain)
    }
}

private extension ReviewTrack {
    var label: String {
        switch mode {
        case .piano: return NR.text("Piano")
        case .names: return NR.text("Note names")
        case .recorder:
            return NR.text("Recorder") + " · " + NR.text(pattern == .baroque ? "Baroque" : "German")
        }
    }
}

struct PracticeHome: View {
    @EnvironmentObject private var model: PracticeModel
    private func choice(_ title: String, _ symbol: String, _ color: Color, _ deck: StudyDeck) -> some View {
        Button { model.select(deck) } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol).foregroundStyle(.white).font(.title3)
                    .frame(width: 43, height: 43).background(color, in: RoundedRectangle(cornerRadius: 14))
                Text(NR.text(title)).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.66)
            }
            .paperCard(.white, spacing: 10)
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(model.active.mode == deck.mode ? NR.blue : .clear, lineWidth: 3))
        }.accessibilityIdentifier("home." + deck.mode.rawValue)
    }
    var body: some View {
        let deck = model.active
        let notes = deck.pitches.filter { $0.clef == deck.pitches.first?.clef }.map(\.note)
        VStack(spacing: 16) {
            ScorePaper(clef: deck.pitches.first?.clef ?? .treble,
                       notes: notes.count >= 6 ? [notes[2], notes[4], notes[5]] : Array(notes.prefix(3)))
                .frame(height: 146).background(NR.paper, in: RoundedRectangle(cornerRadius: 19))
            Text(deck.displayTitle).font(.title3.bold()).foregroundStyle(.white)
            Button { model.start(deck) } label: { Label(NR.text("Start"), systemImage: "music.note") }
                .buttonStyle(RaisedButton()).accessibilityIdentifier("home.start")
        }.padding(.bottom, 8).paperCard(NR.blue)
        HStack(spacing: 11) {
            choice("Piano", "pianokeys", NR.blue, .treble)
            choice("Recorder", "circle.grid.2x2", NR.coral, RecorderPattern.deck)
            choice("Winds", "wind", NR.green, .names)
        }
        let pending = model.pendingGroups
        if !pending.isEmpty {
            ForEach(Array(pending.enumerated()), id: \.offset) { index, group in
                let names = group.notes.map { $0.note.name(model.labels) }.joined(separator: "  ·  ")
                Button { model.start(group.deck) } label: {
                    LessonRow(title: NR.text("Review frequent misses"),
                              detail: group.track.label + "   " + names,
                              icon: "chart.bar.fill", color: NR.red)
                }.accessibilityIdentifier(index == 0 ? "home.mistakes" : "home.mistakes." + group.id)
            }
        } else {
            Button { model.tab = .decks } label: {
                LessonRow(title: NR.text("Choose a deck"), detail: NR.text("Treble, bass and more"), icon: "rectangle.stack")
            }.accessibilityIdentifier("home.decks")
        }
    }
}

struct HistoryView: View {
    @EnvironmentObject private var model: PracticeModel
    var body: some View {
        let records = model.records
        let groups = model.mistakeGroups
        if records.isEmpty {
            VStack(spacing: 20) {
                Image("empty").resizable().scaledToFit().frame(height: 208)
                Text(NR.text("Practice to see your note map")).font(.title2.bold()).multilineTextAlignment(.center)
                Button(NR.text("Start")) { model.start(model.active) }.buttonStyle(RaisedButton())
            }.padding(.top, 20)
        } else {
            VStack(alignment: .leading, spacing: 13) {
                Text(NR.text(model.isPro ? "All practice" : "Last 7 days")).font(.headline)
                Text(String(records.reduce(0) { $0 + $1.attempts.count }) + " " + NR.text("answers"))
                    .font(.title2.bold()).accessibilityIdentifier("history.count")
                if groups.isEmpty {
                    Label(NR.text("No missed notes"), systemImage: "checkmark.circle.fill").foregroundStyle(NR.green)
                }
            }.paperCard()
            ForEach(Array(groups.enumerated()), id: \.offset) { index, group in
                MistakeGroupCard(group: group, index: index)
            }
            WeeklyPracticeCard(days: StudyHistory.dailyPractice(records))
            timing(records)
        }
    }

    private func timing(_ records: [SessionRecord]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if records.contains(where: { !$0.isWidget }) {
                Text(NR.text("Average time per note")).font(.headline)
            }
            let completed = Array(records.filter(\.isFinishedRound).suffix(30))
            if completed.count > 1 {
                Chart {
                    ForEach(Array(completed.enumerated()), id: \.offset) { i, record in
                        LineMark(x: .value("Round", i + 1), y: .value("Seconds", record.average)).foregroundStyle(NR.blue)
                            .symbol(.circle)
                    }
                }.chartXAxis(.hidden).frame(height: 108)
            }
            ForEach(records.suffix(7).reversed()) { record in
                HStack {
                    Text(record.date, format: .dateTime.month().day().hour().minute())
                    Spacer()
                    Text("\(record.score)/\(record.attempts.count)").bold()
                    Text(record.isWidget ? WidgetPracticeText.t("Widget") : NR.decimal(record.average) + " s")
                        .foregroundStyle(NR.muted)
                }.font(.footnote)
            }
        }.paperCard()
    }
}

private struct WeeklyPracticeCard: View {
    let days: [PracticeDay]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(NR.text("Daily answers · Last 7 days")).font(.headline)
            if typeSize.isAccessibilitySize {
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    HStack {
                        Text(day.date, format: .dateTime.month().day())
                        Spacer()
                        Text(String(day.answers)).bold()
                    }.accessibilityElement(children: .ignore)
                        .accessibilityLabel(label(day))
                        .accessibilityIdentifier("history.day.\(index)")
                }
            } else {
                let peak = CGFloat(max(1, days.map(\.answers).max() ?? 0))
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                        VStack(spacing: 6) {
                            Text(String(day.answers)).font(.caption.bold()).monospacedDigit()
                            RoundedRectangle(cornerRadius: 5)
                                .fill(day.answers == 0 ? NR.muted.opacity(0.25) : NR.blue)
                                .frame(width: 17, height: day.answers == 0 ? 2 : max(5, 54 * CGFloat(day.answers) / peak))
                            Text(day.date, format: .dateTime.weekday(.abbreviated))
                                .font(.caption).foregroundStyle(NR.muted)
                        }
                        .lineLimit(1).minimumScaleFactor(0.65)
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(label(day))
                        .accessibilityIdentifier("history.day.\(index)")
                    }
                }
            }
        }.paperCard()
    }

    private func label(_ day: PracticeDay) -> Text {
        Text(day.date, format: .dateTime.month().day()) + Text(verbatim: "  \(day.answers) " +
            NR.text("answers") + "  \(day.correct) " + NR.text("correct answers"))
    }
}

private struct MistakeGroupCard: View {
    @EnvironmentObject private var model: PracticeModel
    let group: ReviewGroup
    let index: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(group.track.label).font(.headline)
            ForEach([Clef.treble, Clef.bass], id: \.self) { clef in
                let pitches = Array(group.notes.filter { $0.clef == clef }.prefix(4))
                if !pitches.isEmpty {
                    ScorePaper(clef: clef, notes: pitches.map(\.note), colors: pitches.map { _ in NR.red },
                               stems: false, labels: model.labels).frame(height: 134)
                    HStack {
                        ForEach(pitches, id: \.self) { pitch in
                            let count = group.counts[pitch, default: 0]
                            Text(pitch.note.name(model.labels) + " ×\(count)")
                                .font(.subheadline.bold()).foregroundStyle(NR.red)
                                .frame(maxWidth: .infinity).lineLimit(1).minimumScaleFactor(0.62)
                        }
                    }
                }
            }
            Button(NR.text("Review missed notes")) { model.start(group.deck) }
                .buttonStyle(RaisedButton(color: NR.blue, text: .white))
                .accessibilityIdentifier(index == 0 ? "history.mistakes" : "history.mistakes." + group.id)
        }.paperCard()
    }
}

struct ResultView: View {
    @EnvironmentObject private var model: PracticeModel
    @State private var openedShare = false
    let round: PracticeRound
    var record: SessionRecord { round.record }
    private var stars: Int { record.score * 10 >= 9 * round.deck.length ? 3 : (record.score * 10 >= 6 * round.deck.length ? 2 : 1) }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 18) {
                    resultCard
                    Button(NR.text("Again")) { model.start(round.deck) }
                        .buttonStyle(RaisedButton()).accessibilityIdentifier("result.again")
                    HStack(spacing: 12) {
                        if !record.missed.isEmpty {
                            Button(NR.text("Review mistakes")) { model.start(record.reviewDeck) }
                                .buttonStyle(RaisedButton(color: .white, text: NR.blue))
                                .accessibilityIdentifier("result.mistakes")
                        }
                        PracticeShareButton(card: .result(record, labels: model.labels)) { openedShare = true }
                            .accessibilityIdentifier("result.share")
                    }
                    Button {
                        let days = Set(model.history.sessions.filter { $0.isFinishedRound && $0.attempts.count > 0 }
                            .map { Calendar.current.startOfDay(for: $0.date) })
                        let eligible = !model.testing && !openedShare && days.count >= 2 &&
                            record.isFinishedRound && record.score * 10 >= 8 * round.deck.length
                        model.home()
                        model.mayRequestReview = eligible
                    } label: {
                        Text(NR.text("Home")).font(.headline).foregroundStyle(.white).frame(minHeight: 45)
                    }.accessibilityIdentifier("result.home")
                }.padding(18).frame(maxWidth: 580, minHeight: geo.size.height).frame(maxWidth: .infinity)
            }
        }.background(NR.blue.ignoresSafeArea())
    }
    private var resultCard: some View {
        VStack(spacing: 14) {
            HStack {
                ForEach(0..<3, id: \.self) { n in
                    Image(systemName: n < stars ? "star.fill" : "star").font(.largeTitle).foregroundStyle(Color.orange)
                }
            }.accessibilityHidden(true)
            Text("\(record.score)/\(round.deck.length)").font(.system(size: 64, weight: .black, design: .rounded))
                .accessibilityIdentifier("result.score")
            Text(NR.text("Average time per note") + "  " + NR.decimal(record.average) + " s")
                .font(.subheadline).foregroundStyle(NR.muted)
            Divider()
            if let first = record.missed.first {
                Text(NR.text("Missed notes")).font(.subheadline.bold()).foregroundStyle(NR.muted)
                let subset = Array(record.missed.filter { $0.clef == first.clef }.prefix(3))
                ScorePaper(clef: first.clef, notes: subset.map(\.note), colors: subset.map { _ in NR.red }, labels: model.labels)
                    .frame(height: 112)
            } else {
                Label(NR.text("All correct!"), systemImage: "checkmark.circle.fill").font(.title3.bold()).foregroundStyle(NR.green)
            }
            ReadingMilestoneRow(record: record, history: model.history) { openedShare = true }
        }.padding(.vertical, 11).paperCard(NR.paper, spacing: 20)
    }
}
