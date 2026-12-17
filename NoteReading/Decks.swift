import SwiftUI
import CoreImage.CIFilterBuiltins
import PhotosUI

struct DecksView: View {
    @EnvironmentObject private var model: PracticeModel
    @State private var editor: StudyDeck?
    @State private var importing = false
    @State private var remove: StudyDeck?
    @State private var shared: StudyDeck?

    var body: some View {
        HStack(spacing: 12) {
            Button {
                if !model.isPro && model.history.decks.contains(where: { $0.source == .personal }) {
                    model.showUpgrade = true
                } else {
                    var deck = StudyDeck.treble
                    deck.id = UUID().uuidString
                    deck.title = ""
                    deck.pitches = Array(deck.pitches.prefix(5))
                    deck.source = .personal
                    editor = deck
                }
            } label: { Label(NR.text("New deck"), systemImage: "plus") }
                .buttonStyle(RaisedButton()).accessibilityIdentifier("decks.new")
            Button { importing = true } label: { Label(NR.text("Import"), systemImage: "qrcode") }
                .buttonStyle(RaisedButton(color: NR.blue, text: .white)).accessibilityIdentifier("decks.import")
        }
        VStack(spacing: 12) {
            ForEach(model.history.decks + StudyDeck.presets + [RecorderPattern.deck]) { deck in
                row(deck)
            }
        }
        .onChange(of: editor != nil || importing || shared != nil || remove != nil) { _, busy in
            model.deckWindowOpen = busy
        }
        .onDisappear { model.deckWindowOpen = false }
        .sheet(item: $editor) { deck in DeckEditor(deck: deck) }
        .sheet(isPresented: $importing) { ImportView() }
        .sheet(item: $shared) { deck in DeckShare(deck: deck) }
        .confirmationDialog(NR.text("Delete this deck?"), isPresented: Binding(
            get: { remove != nil }, set: { if !$0 { remove = nil } }
        ), titleVisibility: .visible) {
            Button(NR.text("Delete"), role: .destructive) { if let remove { model.removeDeck(remove) } }
            Button(NR.text("Cancel"), role: .cancel) {}
        }
    }

    private func row(_ deck: StudyDeck) -> some View {
        HStack(spacing: 12) {
            Button { model.start(deck) } label: {
                HStack(spacing: 12) {
                    Image(systemName: deck.mode == .piano ? "pianokeys" : "music.note")
                        .foregroundStyle(.white).frame(width: 43, height: 43)
                        .background(deck.source == .imported ? NR.green : NR.blue, in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(deck.displayTitle).font(.headline).lineLimit(2)
                        Text(deck.mode == .recorder ? NR.text("Fingering") :
                                "\(deck.pitches.count) " + NR.text("notes") + (deck.seconds > 0 ? " · \(deck.seconds) s" : ""))
                            .font(.subheadline).foregroundStyle(NR.muted)
                    }
                    Spacer(minLength: 1)
                }.multilineTextAlignment(.leading).contentShape(Rectangle())
            }.accessibilityIdentifier("deck." + deck.id)
            if deck.mode == .recorder {
                Image(systemName: "crown.fill").foregroundStyle(NR.gold).accessibilityLabel(NR.text("Advanced"))
            } else if deck.pitches.count <= 16 {
                Button { shared = deck } label: {
                    Image(systemName: "qrcode").font(.title3).foregroundStyle(NR.blue)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(NR.text("Share QR code") + " · " + deck.displayTitle)
                .accessibilityIdentifier("deck.share." + deck.id)
                if deck.source != .builtIn {
                    Menu {
                        if deck.source == .personal {
                            Button(NR.text("Edit"), systemImage: "pencil") { editor = deck }
                        } else if deck.source == .imported {
                            Button(NR.text("Edit a copy"), systemImage: "doc.on.doc") {
                                if !model.isPro && model.history.decks.contains(where: { $0.source == .personal }) {
                                    model.showUpgrade = true
                                } else {
                                    var copy = deck
                                    copy.id = UUID().uuidString
                                    copy.source = .personal
                                    editor = copy
                                }
                            }.accessibilityIdentifier("deck.copy")
                        }
                        Button(NR.text("Delete"), systemImage: "trash", role: .destructive) { remove = deck }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 44, height: 44).foregroundStyle(NR.blue)
                    }.accessibilityLabel(NR.text("Deck options"))
                }
            }
        }.paperCard(.white, spacing: 12)
    }
}

private struct DeckEditor: View {
    @EnvironmentObject private var model: PracticeModel
    @Environment(\.dismiss) private var dismiss
    @State var deck: StudyDeck
    @State private var saveError = false
    var clef: Clef { deck.pitches.first?.clef ?? .treble }
    var pool: [StudyPitch] {
        let source: StudyDeck = clef == .treble ? .treble : .bass
        return source.pitches
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 17) {
                    TextField(NR.text("Deck name"), text: $deck.title)
                        .textInputAutocapitalization(.sentences).paperCard()
                        .accessibilityIdentifier("deck.name")
                    Picker(NR.text("Clef"), selection: Binding(
                        get: { clef }, set: { newClef in
                            let source: StudyDeck = newClef == .treble ? .treble : .bass
                            deck.pitches = Array(source.pitches.prefix(5))
                        })) {
                            Text(NR.text("Treble clef")).tag(Clef.treble)
                            Text(NR.text("Bass clef")).tag(Clef.bass)
                        }.pickerStyle(.segmented)
                    VStack {
                        ScorePaper(clef: clef, notes: Array(deck.pitches.prefix(6)).map(\.note), stems: false)
                            .frame(height: 145)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 9) {
                            ForEach(pool, id: \.self) { pitch in
                                let selected = deck.pitches.contains(pitch)
                                Button {
                                    if selected {
                                        if deck.pitches.count > 1 { deck.pitches.removeAll { $0 == pitch } }
                                    } else {
                                        guard deck.pitches.count < 16 else { return }
                                        deck.pitches.append(pitch)
                                        deck.pitches.sort { $0.note.diatonic < $1.note.diatonic }
                                    }
                                } label: {
                                    Text(pitch.note.name(model.labels)).font(.subheadline.bold())
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .foregroundStyle(selected ? .white : NR.ink)
                                        .background(selected ? NR.blue : NR.paper, in: RoundedRectangle(cornerRadius: 12))
                                }
                            }
                        }
                    }.paperCard()
                    Picker(NR.text("Answer with"), selection: $deck.mode) {
                        Text(NR.text("Piano")).tag(ResponseMode.piano)
                        Text(NR.text("Note names")).tag(ResponseMode.names)
                            .disabled(deck.pitches.contains { $0.note.accidental != .natural })
                    }.pickerStyle(.segmented)
                    HStack {
                        Text(NR.text("Time per note")).bold()
                        Spacer()
                        Picker(NR.text("Time per note"), selection: $deck.seconds) {
                            Text(NR.text("Unlimited")).tag(0)
                            ForEach([5, 10, 15], id: \.self) { n in Text("\(n) s").tag(n) }
                        }
                    }.paperCard()
                    Button(NR.text("Save")) {
                        deck.title = deck.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        if model.storeDeck(deck) { dismiss() } else { saveError = true }
                    }.buttonStyle(RaisedButton()).disabled((try? DeckCode.encode(deck)) == nil)
                        .accessibilityIdentifier("deck.save")
                    if saveError { Text(NR.text("Changes could not be saved. Check free space.")).foregroundStyle(NR.red) }
                    if !deck.title.isEmpty && (try? DeckCode.encode(deck)) == nil {
                        Text(NR.text("Check the deck name and notes.")).foregroundStyle(NR.red)
                    }
                }.padding(17)
            }
            .background(NR.paper)
            .navigationTitle(NR.text("My deck")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(NR.text("Cancel")) { dismiss() } } }
        }
    }
}

private struct DeckShare: View {
    let deck: StudyDeck
    @Environment(\.dismiss) private var dismiss
    private func image(_ code: String) -> Image? {
        let qr = CIFilter.qrCodeGenerator()
        qr.message = Data(code.utf8)
        qr.correctionLevel = "L"
        guard let matrix = qr.outputImage else { return nil }
        let background = CIImage(color: CIColor(red: 1, green: 1, blue: 1))
            .cropped(to: matrix.extent.insetBy(dx: -4, dy: -4))
        let result = matrix.composited(over: background).transformed(by: CGAffineTransform(scaleX: 7, y: 7))
        guard let cg = CIContext().createCGImage(result, from: result.extent) else { return nil }
        return Image(uiImage: UIImage(cgImage: cg))
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let code = try? DeckCode.encode(deck), let qr = image(code) {
                        qr.resizable().interpolation(.none).scaledToFit().padding(22).background(.white)
                        ShareLink(item: qr, preview: SharePreview(deck.displayTitle, image: qr)) {
                            Label(NR.text("Share QR code"), systemImage: "square.and.arrow.up")
                        }.buttonStyle(RaisedButton()).accessibilityIdentifier("deck.qr.send")
                        ShareLink(item: code) { Text(NR.text("Share code")) }
                            .buttonStyle(RaisedButton(color: .white, text: NR.blue))
                            .accessibilityIdentifier("deck.code.send")
                    } else {
                        Text(NR.text("This deck cannot be shared."))
                    }
                }.padding(22)
            }.background(NR.paper).navigationTitle(deck.displayTitle).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(NR.text("Close")) { dismiss() } } }
        }
    }
}

private struct ImportView: View {
    @EnvironmentObject private var model: PracticeModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var candidate: StudyDeck?
    @State private var invalid = false
    @State private var selected: PhotosPickerItem?
    @State private var saveError = false
    @State private var loading = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 19) {
                    if let candidate {
                        Image("import").resizable().scaledToFit().frame(height: 155)
                        Text(candidate.title).font(.title2.bold())
                        Text(candidate.pitches.map { $0.note.name(model.labels) }.joined(separator: " · "))
                            .multilineTextAlignment(.center).paperCard()
                        let known = DeckCode.existing(candidate, in: model.history.decks) != nil
                        if known {
                            Text(NR.text("Already saved")).accessibilityIdentifier("deck.duplicate")
                        }
                        Text(NR.text(candidate.mode == .piano ? "Piano" : "Note names") + " · " +
                             (candidate.seconds == 0 ? NR.text("Unlimited") : String(candidate.seconds) + " s"))
                        Button(NR.text(known ? "Use saved deck" : "Add to my decks")) {
                            if model.storeDeck(candidate) { dismiss() } else { saveError = true }
                        }.buttonStyle(RaisedButton()).accessibilityIdentifier("deck.confirm")
                        if saveError { Text(NR.text("Changes could not be saved. Check free space.")).foregroundStyle(NR.red) }
                    } else {
                        if invalid {
                            Image("torn").resizable().scaledToFit().frame(height: 110)
                            Text(NR.text("Invalid code. Ask the sender to share it again.")).foregroundStyle(NR.red)
                        }
                        if loading { ProgressView() }
                        PhotosPicker(selection: $selected, matching: .images) {
                            Label(NR.text("Choose a QR image"), systemImage: "photo")
                        }.buttonStyle(RaisedButton(color: NR.blue, text: .white))
                        TextField("SF1:…", text: $draft, axis: .vertical)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .lineLimit(3...6).paperCard().accessibilityIdentifier("deck.code")
                        Button(NR.text("Preview")) { preview(draft) }.buttonStyle(RaisedButton())
                            .disabled(loading || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("deck.preview")
                    }
                }.padding(20)
            }
            .background(NR.paper)
            .navigationTitle(NR.text("Import")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(NR.text("Cancel")) { dismiss() } } }
            .task(id: selected) {
                guard let selected else { return }
                loading = true
                defer {
                    if self.selected == selected { self.selected = nil; loading = false }
                }
                let data = try? await selected.loadTransferable(type: Data.self)
                guard !Task.isCancelled, self.selected == selected, candidate == nil else { return }
                guard let data, data.count <= 20_000_000 else { invalid = true; return }
                let code = await Task.detached(priority: .userInitiated) { () -> String? in
                    guard let ci = CIImage(data: data, options: [.applyOrientationProperty: true]),
                          ci.extent.width * ci.extent.height <= 50_000_000,
                          let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                                    options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]) else { return nil }
                    let payloads = detector.features(in: ci).map { ($0 as? CIQRCodeFeature)?.messageString }
                    return try? DeckCode.oneQR(payloads)
                }.value
                guard !Task.isCancelled, self.selected == selected, candidate == nil else { return }
                guard let code else { invalid = true; return }
                preview(code)
            }
        }
    }
    private func preview(_ code: String) {
        candidate = try? DeckCode.decode(code)
        invalid = candidate == nil
    }
}
