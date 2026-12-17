import SwiftUI
import UIKit

private struct ReadingSharePayload: Identifiable {
    let id = UUID()
    let image: UIImage
    let text: String
}

private struct ReadingShareSheet: UIViewControllerRepresentable {
    let payload: ReadingSharePayload

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [payload.image, payload.text], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct PracticeShareButton: View {
    let card: PracticeShareCard
    let onOpen: () -> Void

    @State private var payload: ReadingSharePayload?
    @State private var failed = false

    init(card: PracticeShareCard, onOpen: @escaping () -> Void = {}) {
        self.card = card
        self.onOpen = onOpen
    }

    var body: some View {
        Button {
            guard payload == nil else { return }
            guard let image = card.render() else { failed = true; return }
            onOpen()
            payload = ReadingSharePayload(image: image, text: card.caption)
        } label: {
            Label(NR.text("Share"), systemImage: "square.and.arrow.up")
        }
        .buttonStyle(RaisedButton(color: .white, text: NR.blue))
        .sheet(item: $payload) { item in ReadingShareSheet(payload: item) }
        .alert(ReadingCardText.text("Could not create the card. Please try again."), isPresented: $failed) {
            Button(NR.text("OK"), role: .cancel) {}
        }
    }
}

struct ReadingMilestoneRow: View {
    let record: SessionRecord
    let history: StudyHistory
    let onOpen: () -> Void

    var body: some View {
        ForEach(history.milestones(in: record, calendar: .current)) { milestone in
            VStack(spacing: 10) {
                Divider()
                Image("trophy").resizable().scaledToFit().frame(height: 82).accessibilityHidden(true)
                Text(ReadingCardText.achievement(milestone))
                    .font(.title3.bold()).multilineTextAlignment(.center).foregroundStyle(NR.ink)
                PracticeShareButton(card: .milestone(milestone), onOpen: onOpen)
                    .accessibilityLabel(NR.text("Share") + " · " + ReadingCardText.achievement(milestone))
                    .accessibilityIdentifier("milestone.share." + String(milestone.value))
            }
        }
    }
}
