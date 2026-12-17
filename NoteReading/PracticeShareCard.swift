import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

private struct ReadingStoreMark {
    let shortLink: String
    let code: UIImage

    init?() {
        guard let url = PracticeShareCard.configuredStoreURL, let host = url.host else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let modules = filter.outputImage else { return nil }

        let bounds = modules.extent.insetBy(dx: -4, dy: -4)
        let factor = floor(192 / bounds.width)
        guard factor >= 1 else { return nil }
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: bounds)
        let scaled = modules.composited(over: white).transformed(by: CGAffineTransform(scaleX: factor, y: factor))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        code = UIImage(cgImage: cg, scale: 3, orientation: .up)
        shortLink = host + url.path
    }
}

extension PracticeShareCard {
    @MainActor
    func render() -> UIImage? {
        let page = ReadingCardPage(card: self, store: ReadingStoreMark())
            .environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, .large)
            .environment(\.displayScale, 3)
            .environment(\.layoutDirection, .leftToRight)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

private struct ReadingCardPage: View {
    let card: PracticeShareCard
    let store: ReadingStoreMark?

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "music.note").foregroundStyle(NR.gold)
                Text(NR.text("Note Reading")).font(.system(size: 18, weight: .heavy, design: .rounded))
                Spacer(minLength: 6)
                Text(card.heading).font(.system(size: 15, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
            .frame(width: 316, height: 32)

            content
                .fontDesign(.rounded)
                .foregroundStyle(NR.ink)
                .frame(width: 304, height: 280)
                .paperCard(NR.paper, spacing: 12)
                .frame(width: 328, height: 304)

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(ReadingCardText.topic)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(NR.gold)
                    if let store {
                        Text(verbatim: store.shortLink)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.white)
                    }
                }.lineLimit(1).minimumScaleFactor(0.75)
                if let store {
                    Spacer(minLength: 0)
                    Image(uiImage: store.code).interpolation(.none).fixedSize()
                }
            }.frame(width: 316, height: 70)
        }
        .frame(width: 360, height: 450)
        .background(NR.blue)
    }

    @ViewBuilder private var content: some View {
        switch card {
        case .score(let score):
            result(score)
        case .duel(let top, let bottom):
            VStack(spacing: 9) {
                Image("duel").resizable().scaledToFit().frame(width: 280, height: 161)
                HStack(spacing: 7) {
                    player(ReadingCardText.text("Top"), top, NR.blue)
                    Text(verbatim: ":").font(.system(size: 36, weight: .black, design: .rounded))
                        .foregroundStyle(NR.muted).padding(.bottom, 23)
                    player(ReadingCardText.text("Bottom"), bottom, NR.red)
                }
            }
        case .milestone(let milestone):
            VStack(spacing: 4) {
                Image("trophy").resizable().scaledToFit().frame(width: 240, height: 162)
                Text(String(milestone.value))
                    .font(.system(size: 64, weight: .black, design: .rounded)).foregroundStyle(NR.blue)
                Text(ReadingCardText.achievement(milestone))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    private func player(_ name: String, _ score: Int, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(String(score)).font(.system(size: 60, weight: .black, design: .rounded))
                .foregroundStyle(color)
            Text(name).font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(NR.muted)
        }.frame(width: 100)
    }

    private func result(_ score: ReadingScore) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { n in
                    Image(systemName: n < score.stars ? "star.fill" : "star")
                }
            }.font(.system(size: 33)).foregroundStyle(Color(red: 0.91, green: 0.65, blue: 0.12))
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(String(score.correct))
                    .font(.system(size: 64, weight: .black, design: .rounded))
                Text("/ " + String(score.total))
                    .font(.system(size: 31, weight: .bold, design: .rounded)).foregroundStyle(NR.muted)
            }
            Text(score.timeText).font(.system(size: 17, weight: .medium, design: .rounded))
                .foregroundStyle(NR.muted)
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: 276, y: 0))
            }
            .stroke(NR.muted.opacity(0.42), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .frame(width: 276, height: 1).padding(.vertical, 6)
            if score.misses.isEmpty {
                Label(NR.text("All correct!"), systemImage: "checkmark.circle.fill")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(NR.green).frame(height: 64)
            } else {
                Text(NR.text("Missed notes")).foregroundStyle(NR.muted).font(.subheadline.bold())
                HStack(spacing: 3) {
                    ForEach(score.misses, id: \.pitch) { miss in
                        VStack(spacing: 0) {
                            ScorePaper(clef: miss.pitch.clef, notes: [miss.pitch.note], colors: [NR.red])
                                .frame(height: 66)
                            Text(miss.detail).font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(NR.red).lineLimit(1).minimumScaleFactor(0.68)
                        }
                        .frame(maxWidth: score.misses.count == 1 ? 184 : .infinity)
                    }
                }
            }
        }
    }
}
