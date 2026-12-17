import SwiftUI
import Combine

struct QuestionView: View {
    @EnvironmentObject private var model: PracticeModel
    let round: PracticeRound
    private let clock = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()
    @Environment(\.scenePhase) private var scenePhase
    @State private var now = Date()

    var body: some View {
        GeometryReader { frame in
            let horizontal = frame.size.width > frame.size.height * 1.35
            VStack(spacing: 12) {
                header
                ProgressView(value: Double(model.step), total: Double(round.deck.length))
                    .tint(NR.gold).background(Color.white.opacity(0.18), in: Capsule())
                if horizontal {
                    HStack(spacing: 15) {
                        score
                        controls
                    }
                } else {
                    VStack(spacing: 20) {
                        score
                        controls
                    }
                }
                if round.feedback == false {
                    Button(NR.text("Next")) { model.advance() }
                        .buttonStyle(RaisedButton()).accessibilityIdentifier("session.next")
                }
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 12)
            .frame(maxWidth: 960).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(NR.blue.ignoresSafeArea())
        .sensoryFeedback(.success, trigger: round.record.attempts.count) { _, _ in round.feedback == true }
        .onReceive(clock) { value in
            guard scenePhase == .active, round.feedback == nil, round.deck.seconds > 0 else { return }
            now = value
            if value.timeIntervalSince(model.origin) >= Double(round.deck.seconds) { model.answer(nil) }
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            RoundButton(icon: "xmark", title: "Close", dark: true, action: model.home)
                .accessibilityIdentifier("session.close")
            Text(round.deck.displayTitle)
                .font(.subheadline.bold()).foregroundStyle(.white).lineLimit(1)
                .padding(.horizontal, 11).padding(.vertical, 8).background(.white.opacity(0.15), in: Capsule())
            Spacer(minLength: 1)
            if round.deck.seconds > 0, round.feedback == nil {
                let remain = min(round.deck.seconds, max(0, round.deck.seconds - Int(now.timeIntervalSince(model.origin))))
                Text("\(remain)s").foregroundStyle(.white).font(.subheadline.monospacedDigit().bold())
            }
            Text("\(model.step)/\(round.deck.length)")
                .font(.subheadline.bold().monospacedDigit()).foregroundStyle(.white)
                .accessibilityIdentifier("session.progress")
            Label(String(model.history.streak), systemImage: "flame.fill")
                .font(.subheadline.bold()).foregroundStyle(NR.ink)
                .padding(.horizontal, 10).padding(.vertical, 8).background(NR.gold, in: Capsule())
                .accessibilityLabel(NR.text("Streak") + " \(model.history.streak)")
        }
    }

    private var anchor: Note {
        let note = round.current.note
        let options: [Note] = round.current.clef == .bass
            ? [Note(.f, 3), Note(.c, 3), Note(.c, 4)] : [Note(.g, 4), Note(.c, 4), Note(.c, 5), Note(.g, 5)]
        return options.min { abs($0.diatonic - note.diatonic) < abs($1.diatonic - note.diatonic) } ?? Note(.c, 4)
    }

    private var message: String {
        let note = round.current.note
        let name = note.name(model.labels)
        if round.feedback == true { return "✓  " + name }
        let distance = note.diatonic - anchor.diatonic
        let prefix = round.response == nil ? NR.text("Time’s up") + "  " : ""
        if distance == 0 { return prefix + NR.text("Answer") + "  " + name }
        let direction = distance > 0 ? "↑" : "↓"
        return prefix + name + "   ·   " + anchor.name(model.labels) + "  " + direction + " \(abs(distance))"
    }

    private var score: some View {
        let correct = round.feedback == true
        let wrong = round.feedback == false
        let pitch = round.current
        let showAnchor = wrong && pitch.note.diatonic != anchor.diatonic
        let color = correct ? NR.green : (wrong ? NR.red : NR.ink)
        return VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                ScorePaper(clef: pitch.clef, notes: showAnchor ? [anchor, pitch.note] : [pitch.note],
                           colors: showAnchor ? [NR.blue, color] : [color],
                           highlight: round.feedback == nil ? nil : color.opacity(0.16),
                           labels: wrong ? model.labels : nil)
                    .accessibilityIdentifier("session.staff")
                if round.deck.mode == .recorder {
                    Text(model.recorder == .german ? NR.text("German") : NR.text("Baroque"))
                        .font(.caption.bold()).foregroundStyle(NR.muted)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                }
            }
            if round.feedback != nil {
                Text(message).font(.headline).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 9).frame(maxWidth: .infinity, minHeight: 46)
                    .background(color)
                    .accessibilityIdentifier("session.feedback")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(NR.paper)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color(red: 0.88, green: 0.82, blue: 0.69), radius: 0, y: 5)
    }

    @ViewBuilder private var controls: some View {
        Group {
            switch round.deck.mode {
            case .piano:
                PianoKeys(round: round)
            case .names:
                let options = round.noteNameChoices
                VStack(spacing: 12) {
                    ForEach(0..<2, id: \.self) { row in
                        HStack(spacing: 10) {
                            ForEach(row == 0 ? Array(options.prefix(4)) : Array(options.suffix(3)), id: \.self) { choice in
                                let key = choice.pitchClass
                                Button { model.answer(key) } label: {
                                    Text(WidgetNoteQuestion.label(choice, style: model.labels))
                                        .font(.title2.bold()).foregroundStyle(NR.ink)
                                        .lineLimit(1).minimumScaleFactor(0.6)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .background(round.buttonTint(key) ?? NR.paper, in: RoundedRectangle(cornerRadius: 19))
                                }
                                .buttonStyle(.plain).accessibilityIdentifier("key.\(key)")
                            }
                        }
                    }
                }
            case .recorder:
                HStack(spacing: 9) {
                    let choices = RecorderPattern.choices(for: round.current.note, question: model.step)
                    ForEach(Array(choices.enumerated()), id: \.offset) { index, note in
                        Button { model.answer(note.midi, fingering: note) } label: {
                            RecorderGraphic(pressed: model.recorder.closed(note) ?? [])
                                .padding(.horizontal, 4).padding(.vertical, 10)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(NR.paper, in: RoundedRectangle(cornerRadius: 18))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 18).stroke(round.buttonTint(note.midi) ?? .clear, lineWidth: 5)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(NR.text("Fingering") + " \(index + 1)")
                        .accessibilityValue((model.recorder.closed(note) ?? []).sorted().map { String($0) }.joined(separator: ", "))
                        .accessibilityIdentifier("fingering.\(index)")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .disabled(round.feedback != nil)
    }
}

extension PracticeRound {
    var noteNameChoices: [Note] {
        let target = current.note
        return Letter.allCases.map { Note($0, target.octave, target.accidental) }
    }
}

private extension PracticeRound {
    func buttonTint(_ key: Int) -> Color? {
        guard feedback != nil else { return nil }
        if key == (deck.mode == .recorder ? current.note.midi : current.note.pitchClass) { return NR.green }
        return response == key ? NR.red : nil
    }
}

private struct PianoKeys: View {
    @EnvironmentObject private var model: PracticeModel
    let round: PracticeRound
    private let white = [0, 2, 4, 5, 7, 9, 11]
    private let black = [1, 3, 6, 8, 10]

    var body: some View {
        GeometryReader { frame in
            let width = frame.size.width / 7
            let height = frame.size.height
            ZStack(alignment: .topLeading) {
                ForEach(white, id: \.self) { key in
                    let i = white.firstIndex(of: key) ?? 0
                    let selected = round.buttonTint(key)
                    Button { model.answer(key) } label: {
                        Text(model.labels.names[i])
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .minimumScaleFactor(0.6).lineLimit(1)
                            .foregroundStyle(selected == nil ? NR.ink : Color.white)
                            .padding(.bottom, min(16, height * 0.09))
                            .frame(width: max(1, width - 3), height: height, alignment: .bottom)
                            .background(LinearGradient(colors: [selected ?? .white, selected ?? Color(white: 0.945)],
                                                       startPoint: .top, endPoint: .bottom))
                            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 11, bottomTrailingRadius: 11))
                            .shadow(color: Color(white: 0.76), radius: 0, y: 4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: CGFloat(i) * width + 1.5)
                    .accessibilityIdentifier("key.\(key)")
                }
                ForEach(black, id: \.self) { key in
                    let slot = white.firstIndex(of: key - 1) ?? 0
                    let selected = round.buttonTint(key)
                    Button { model.answer(key) } label: {
                        UnevenRoundedRectangle(bottomLeadingRadius: 7, bottomTrailingRadius: 7)
                            .fill(LinearGradient(colors: [selected ?? Color(white: 0.17), selected ?? Color(white: 0.065)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: width * 0.64, height: height * 0.59)
                            .shadow(color: .black.opacity(0.35), radius: 4, y: 5)
                    }
                    .buttonStyle(.plain)
                    .offset(x: width * (CGFloat(slot) + 0.68))
                    .accessibilityLabel(model.labels.names[slot] + "♯")
                    .accessibilityIdentifier("key.\(key)")
                }
            }
        }
    }
}

private struct RecorderGraphic: View {
    let pressed: Set<Int>
    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let w = geo.size.width
            let width = min(w * 0.64, h * 0.22)
            let dot = min(width * 0.65, h / 10)
            ZStack(alignment: .topLeading) {
                Capsule().fill(NR.blue).frame(width: width, height: h)
                    .position(x: w * 0.62, y: h * 0.5)
                ForEach(0..<8, id: \.self) { hole in
                    let row = max(0, hole - 1)
                    let offset = CGFloat(row) * 0.12 + (row >= 3 ? 0.05 : 0) + 0.115
                    Circle().fill(pressed.contains(hole) ? NR.gold : (hole == 0 ? Color.white : NR.ink))
                        .frame(width: dot, height: dot)
                        .overlay(Circle().stroke(hole == 0 ? NR.blue : .white.opacity(0.68), lineWidth: hole == 0 ? 2 : 1))
                        .position(x: w * (hole == 0 ? 0.145 : 0.62), y: h * offset)
                }
            }
        }
    }
}
