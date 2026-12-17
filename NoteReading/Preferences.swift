import SwiftUI
import StoreKit

struct PreferencesView: View {
    @EnvironmentObject private var model: PracticeModel
    @Environment(\.dismiss) private var dismiss
    @State private var upgrade = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(NR.text("Note names"), selection: Binding(get: { model.labels }, set: model.setLabels)) {
                        ForEach(ReadingLabels.allCases, id: \.self) { labels in
                            Text(labels.names.prefix(3).joined(separator: " ")).tag(labels)
                        }
                    }
                    Picker(NR.text("Recorder"), selection: Binding(get: { model.recorder }, set: model.setRecorder)) {
                        Text(NR.text("German")).tag(RecorderPattern.german)
                        Text(NR.text("Baroque")).tag(RecorderPattern.baroque)
                    }
                } footer: {
                    Text(NR.text("Written C4 to D5, natural notes. Yellow holes are covered."))
                }
                Section {
                    Button { upgrade = true } label: {
                        Label(NR.text(model.isPro ? "Premium unlocked" : "Unlock Premium"), systemImage: "crown")
                    }.accessibilityIdentifier("settings.premium")
                    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
                    Link(destination: URL(string: "mailto:2522855586@qq.com?subject=Note%20Reading%20\(version)%20Feedback")!) {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(NR.text("Contact Us"), systemImage: "envelope").font(.headline)
                            Text(verbatim: NR.text("Feedback:") + " 2522855586@qq.com")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }.multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel(NR.text("Contact Us") + " · " + NR.text("Feedback:") + " 2522855586@qq.com")
                    .accessibilityIdentifier("settings.feedback")
                }
            }
            .scrollContentBackground(.hidden).background(NR.paper)
            .navigationTitle(NR.text("Settings"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(NR.text("Close")) { dismiss() } } }
        }.sheet(isPresented: $upgrade) { UpgradeView() }
    }
}

struct UpgradeView: View {
    @EnvironmentObject private var model: PracticeModel
    @Environment(\.dismiss) private var dismiss
    @State private var product: Product?
    @State private var status = ""
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Image(systemName: model.isPro ? "checkmark.circle.fill" : "lock.fill")
                        .font(.title2).frame(width: 65, height: 65).background(NR.gold, in: RoundedRectangle(cornerRadius: 22))
                    Text(NR.text(model.isPro ? "Premium unlocked" : "Unlock Premium")).font(.title.bold())
                    if !model.isPro {
                        Text(NR.text("Five advanced rounds per week. Basic practice stays free."))
                            .multilineTextAlignment(.center)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(["Unlimited recorder rounds and duels", "Unlimited custom decks", "Full history"], id: \.self) { title in
                            Label(NR.text(title), systemImage: "checkmark.circle.fill").foregroundStyle(NR.green)
                        }
                    }.paperCard()
                    if !status.isEmpty { Text(status).font(.callout).multilineTextAlignment(.center) }
                    if !model.isPro {
                        if let product {
                            Button(product.displayPrice + "  ·  " + NR.text("One-time purchase")) {
                                Task { await buy(product) }
                            }.buttonStyle(RaisedButton()).disabled(busy)
                        } else if status.isEmpty {
                            ProgressView()
                        } else {
                            Button(NR.text("Retry")) { Task { await load() } }.disabled(busy)
                        }
                        Button(NR.text("Restore purchases")) {
                            Task { await restore() }
                        }.frame(minHeight: 44).disabled(busy)
                    }
                    Button(NR.text("Back to practice")) { dismiss() }
                        .buttonStyle(RaisedButton(color: .white, text: NR.blue))
                }.padding(22)
            }
            .background(NR.paper)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(NR.text("Close")) { dismiss() } } }
        }.task { await load() }
    }

    private func load() async {
        guard !model.isPro else { return }
        busy = true
        defer { busy = false }
        status = ""
        do {
            product = try await Product.products(for: [PracticeModel.productID]).first
            if product == nil { status = NR.text("The store is unavailable. Try again later.") }
        } catch { status = NR.text("The store is unavailable. Try again later.") }
    }

    private func buy(_ product: Product) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                guard transaction.productID == PracticeModel.productID else { return }
                await model.updateEntitlement()
                if model.isPro { await transaction.finish(); dismiss() }
                else { status = NR.text("Purchase status unconfirmed. Check your purchase history.") }
            case .pending: status = NR.text("Waiting for approval")
            case .userCancelled: break
            default: status = NR.text("Purchase status unconfirmed. Check your purchase history.")
            }
        } catch { status = NR.text("Purchase status unconfirmed. Check your purchase history.") }
    }

    private func restore() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await AppStore.sync()
            await model.updateEntitlement()
            status = NR.text(model.isPro ? "Premium unlocked" : "No previous purchase found.")
        } catch { status = NR.text("The store is unavailable. Try again later.") }
    }
}
