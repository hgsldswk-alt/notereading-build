import SwiftUI

struct DuelIntro: View {
    @EnvironmentObject private var model: PracticeModel
    var body: some View {
        VStack(spacing: 20) {
            Image("duel").resizable().scaledToFit().frame(height: 230)
            Text(NR.text("Play face to face")).font(.title.bold())
            Text(NR.text("Ten notes. The first correct tap scores.")).multilineTextAlignment(.center)
            Button(NR.text("Start")) {
                if model.useAdvancedRound() { model.screen = .duel }
            }.buttonStyle(RaisedButton()).accessibilityIdentifier("duel.start")
        }
    }
}

struct DuelView: View {
    @EnvironmentObject private var model: PracticeModel
    @State private var top = 0
    @State private var bottom = 0
    @State private var question = 0
    @State private var selected = Set<Int>()
    @State private var resolved = false
    @State private var pitch = Note(.g, 4)
    @State private var choices = [2, 4, 6, 0]

    var body: some View {
        if question >= 10 {
            VStack(spacing: 18) {
                VStack(spacing: 13) {
                    Image("duel").resizable().scaledToFit().frame(height: 185)
                    Text("\(top) : \(bottom)").font(.system(size: 58, weight: .black, design: .rounded))
                    Text(NR.text("Top / Bottom"))
                }.paperCard(NR.paper)
                Button(NR.text("Again")) {
                    if model.useAdvancedRound() {
                        top = 0
                        bottom = 0
                        question = 0
                        renew()
                    }
                }.buttonStyle(RaisedButton())
                PracticeShareButton(card: .duel(top: top, bottom: bottom))
                    .accessibilityIdentifier("duel.share")
                Button(NR.text("Home")) { model.home() }.foregroundStyle(.white).frame(minHeight: 44)
            }
            .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(NR.blue.ignoresSafeArea())
        } else {
            VStack(spacing: 0) {
                half(0).rotationEffect(.degrees(180))
                half(1)
            }
            .overlay(alignment: .leading) {
                RoundButton(icon: "xmark", title: "Close", action: model.home)
                    .accessibilityIdentifier("duel.close")
            }
            .task(id: resolved) {
                guard resolved else { return }
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                question += 1
                renew()
            }
        }
    }

    private func half(_ side: Int) -> some View {
        VStack(spacing: 8) {
            ScorePaper(clef: .treble, notes: [pitch], colors: [resolved ? NR.green : NR.ink])
                .background(NR.paper, in: RoundedRectangle(cornerRadius: 22))
            HStack {
                Text("\(question + 1) / 10")
                Spacer()
                Text(String(side == 0 ? top : bottom))
            }.font(.headline).foregroundStyle(.white)
            HStack {
                ForEach(choices, id: \.self) { option in
                    let correct = option == pitch.letter.rawValue
                    Button(model.labels.names[option]) {
                        guard !resolved, !selected.contains(side) else { return }
                        selected.insert(side)
                        if correct {
                            if side == 0 { top += 1 } else { bottom += 1 }
                        }
                        resolved = correct || selected.count == 2
                    }
                    .buttonStyle(RaisedButton(color: resolved && correct ? NR.green : NR.paper,
                                              text: resolved && correct ? .white : NR.ink))
                    .opacity(selected.contains(side) && !resolved ? 0.52 : 1)
                }
            }
        }.padding(.horizontal, 22).padding(.vertical, 12)
            .background(side == 0 ? NR.blue : NR.red)
    }
    private func renew() {
        let options = StudyDeck.treble.pitches.filter { $0.note != pitch }
        pitch = options.randomElement()?.note ?? Note(.g, 4)
        let target = pitch.letter.rawValue
        choices = ([target] + Array((0...6).filter { $0 != target }.shuffled().prefix(3))).shuffled()
        selected.removeAll()
        resolved = false
    }
}
