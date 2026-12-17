import SwiftUI
import StoreKit
import WidgetKit

enum NR {
    static func text(_ key: String) -> String {
        NSLocalizedString(key, tableName: "Practice", comment: "")
    }
    static let blue = Color(red: 0.169, green: 0.298, blue: 0.608)
    static let ink = Color(red: 0.106, green: 0.165, blue: 0.322)
    static let paper = Color(red: 1, green: 0.973, blue: 0.906)
    static let gold = Color(red: 0.965, green: 0.827, blue: 0.396)
    static let green = Color(red: 0.129, green: 0.478, blue: 0.322)
    static let red = Color(red: 0.74, green: 0.258, blue: 0.16)
    static let muted = Color(red: 0.333, green: 0.392, blue: 0.51)
    static let coral = Color(red: 0.925, green: 0.395, blue: 0.266)
    static func decimal(_ n: Double) -> String {
        n.formatted(.number.precision(.fractionLength(1)))
    }
}

extension StudyDeck {
    var displayTitle: String {
        source == .personal || source == .imported ? title : NR.text(title)
    }
}

@MainActor final class PracticeModel: ObservableObject {
    enum Tab: String, CaseIterable { case practice, decks, history, duel }
    enum Screen { case welcome, main, question, result, duel }
    @Published private(set) var history: StudyHistory
    @Published private(set) var round: PracticeRound?
    @Published var tab = Tab.practice
    @Published var screen = Screen.welcome
    @Published var notice: String?
    @Published var settings = false
    @Published var mayRequestReview = false
    @Published var deckWindowOpen = false
    @Published var showUpgrade = false
    @Published var progressSaved = true
    @Published private(set) var origin: Date = .now
    let testing: Bool
    let disk: HistoryDisk
    private var canSave = true
    private var waitingSince: Date?
    private(set) var debugAccess = false
    static let productID = "com.hgsldswk.notereading.pro"
    @Published private(set) var purchased = false
    var isPro: Bool { debugAccess || purchased }
    func updateEntitlement() async {
        guard !testing else { return }
        var verified = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let tx) = result, tx.productID == Self.productID, tx.revocationDate == nil {
                verified = true
            }
        }
        purchased = verified
    }
    func observePurchases() async {
        guard !testing else { return }
        for await result in StoreKit.Transaction.updates {
            if case .verified(let tx) = result, tx.productID == Self.productID {
                await updateEntitlement()
                if purchased || tx.revocationDate != nil { await tx.finish() }
            }
        }
    }
    var library: [StudyDeck] { StudyDeck.presets + [RecorderPattern.deck] + history.decks }
    var active: StudyDeck { library.first { $0.id == history.lastDeckID } ?? .treble }
    var labels: ReadingLabels {
        history.labels ?? (Locale.preferredLanguages.first?.hasPrefix("ja") == true ? .katakana : .letters)
    }
    var records: [SessionRecord] { isPro ? history.sessions : history.recent() }
    var mistakeGroups: [ReviewGroup] { StudyHistory.reviewGroups(records, pendingOnly: false) }
    var pendingGroups: [ReviewGroup] { StudyHistory.reviewGroups(records, pendingOnly: true, limit: 2) }
    var step: Int { (round?.record.attempts.count ?? 0) + (round?.feedback == nil ? 1 : 0) }

    init() {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        let sandbox = args.contains("-ui-testing")
        let reset = sandbox && args.contains("-reset")
        let home = sandbox && args.contains("-home")
        debugAccess = sandbox && args.contains("-premium")
        #else
        let sandbox = false, reset = false, home = false
        #endif
        testing = sandbox
        let root = URL.applicationSupportDirectory
        let store = HistoryDisk(file: root.appendingPathComponent(sandbox ? "UITests.v1.json" : "Practice.v1.json"))
        disk = store
        do {
            if reset { try store.write(StudyHistory()) }
            let loaded = try store.read()
            history = loaded
            if home || loaded.lastDeckID != nil { screen = .main }
        } catch {
            history = StudyHistory()
            canSave = false
            progressSaved = false
            notice = NR.text("History could not be read. The original file has been preserved.")
        }
    }

    func syncWidgetPractice() {
        guard !testing, canSave, progressSaved else { return }
        var draft = history
        do {
            let changed = try WidgetPracticeStore().sync(history: &draft, labels: labels, persist: disk.write)
            if draft.sessions != history.sessions { history = draft }
            if changed { WidgetCenter.shared.reloadTimelines(ofKind: WidgetPracticeStore.kind) }
        } catch {
            if draft.sessions != history.sessions { history = draft }
        }
    }

    func save() {
        guard canSave else { return }
        do {
            try disk.write(history)
            progressSaved = true
        } catch {
            if progressSaved { notice = NR.text("Changes could not be saved. Check free space.") }
            progressSaved = false
        }
    }

    var recorder: RecorderPattern { round?.record.pattern ?? history.recorder ?? .german }
    func setRecorder(_ value: RecorderPattern) { history.recorder = value; save() }
    func setLabels(_ value: ReadingLabels) { history.labels = value; save(); syncWidgetPractice() }

    func select(_ deck: StudyDeck) {
        history.lastDeckID = deck.id
        save()
    }
    func storeDeck(_ deck: StudyDeck) -> Bool {
        guard canSave, (try? DeckCode.encode(deck)) != nil else { return false }
        let updated = DeckCode.inserting(deck, into: history)
        do {
            try disk.write(updated)
            history = updated
            progressSaved = true
            syncWidgetPractice()
            return true
        } catch {
            return false
        }
    }
    func removeDeck(_ deck: StudyDeck) {
        history.decks.removeAll { $0.id == deck.id }
        if history.lastDeckID == deck.id { history.lastDeckID = StudyDeck.treble.id }
        save()
        syncWidgetPractice()
    }

    func start(_ deck: StudyDeck) {
        guard let fresh = PracticeRound(deck: deck, ordered: testing, recorder: history.recorder ?? .german) else { return }
        if deck.mode == .recorder && !useAdvancedRound() { return }
        if deck.source != .review { select(deck) }
        round = fresh
        origin = Date()
        waitingSince = nil
        screen = .question
    }
    func answer(_ key: Int?, fingering: Note? = nil) {
        guard screen == .question, var current = round, waitingSince == nil else { return }
        let elapsed = Date().timeIntervalSince(origin)
        guard current.answer(key, elapsed: elapsed, fingering: fingering) else { return }
        round = current
        history.streak = current.feedback == true ? history.streak + 1 : 0
        history.bestStreak = max(history.bestStreak, history.streak)
        history.upsert(current.record)
        save()
        if current.feedback == true {
            let id = current.record.id, count = current.record.attempts.count
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                guard let self, self.screen == .question, self.round?.record.id == id,
                      self.round?.record.attempts.count == count else { return }
                self.advance()
            }
        }
    }
    func advance() {
        guard var current = round, current.feedback != nil else { return }
        if current.record.completed {
            screen = .result
        } else {
            current.advance()
            origin = Date()
            if waitingSince != nil { waitingSince = origin }
            round = current
        }
    }
    func setStatus(active: Bool) {
        if active {
            if let waitingSince { origin = origin.addingTimeInterval(Date().timeIntervalSince(waitingSince)) }
            waitingSince = nil
        } else if waitingSince == nil {
            waitingSince = Date()
            if !progressSaved { save() }
        }
    }
    func home() {
        round = nil
        screen = .main
        tab = .practice
    }
    func useAdvancedRound() -> Bool {
        if isPro { return true }
        guard history.weekly.consume() else { showUpgrade = true; return false }
        save()
        return true
    }
}

@main @MainActor struct NoteReadingApp: App {
    private struct WidgetRoute: Identifiable { let id: UUID }
    @State private var pending: UUID?
    @State private var widgetRoute: WidgetRoute?
    @StateObject private var model = PracticeModel()
    @Environment(\.requestReview) private var requestReview
    private var canPresent: Bool {
        scenePhase == .active && widgetRoute == nil && !model.settings && !model.deckWindowOpen
            && !model.showUpgrade && model.notice == nil
    }

    private func openPendingQuestion() {
        guard canPresent, let id = pending else { return }
        pending = nil
        model.setStatus(active: false)
        widgetRoute = WidgetRoute(id: id)
    }
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            ZStack {
                NR.paper.ignoresSafeArea()
                switch model.screen {
                #if DEBUG
                case _ where model.testing && ProcessInfo.processInfo.arguments.contains("-storeWidget"):
                    StoreWidgetPreview()
                #endif
                case .welcome: WelcomeScreen()
                case .main: PracticeRoot()
                case .question:
                    if let round = model.round { QuestionView(round: round) }
                case .result:
                    if let round = model.round { ResultView(round: round) }
                case .duel: DuelView()
                }
            }
            .sheet(item: $widgetRoute, onDismiss: {
                model.setStatus(active: scenePhase == .active && widgetRoute == nil)
                openPendingQuestion()
            }) { route in
                WidgetQuestionSheet(questionID: route.id) { model.syncWidgetPractice() }
            }
            .onOpenURL { url in
                guard !model.testing, let id = WidgetPracticeStore.questionID(from: url),
                      widgetRoute?.id != id else { return }
                pending = id
                openPendingQuestion()
            }
            .onChange(of: canPresent) { _, ready in
                if ready { openPendingQuestion() }
            }
            .sheet(isPresented: $model.settings) { PreferencesView() }
            .sheet(isPresented: $model.showUpgrade) { UpgradeView() }
            .alert(NR.text("Note Reading"), isPresented: Binding(
                get: { model.notice != nil }, set: { if !$0 { model.notice = nil } }
            )) {
                Button(NR.text("OK")) { model.notice = nil }
            } message: { Text(model.notice ?? "") }
            .foregroundStyle(NR.ink)
            .tint(NR.blue)
            .preferredColorScheme(.light)
            .environmentObject(model)
            .task(id: model.mayRequestReview) {
                guard model.mayRequestReview else { return }
                defer { model.mayRequestReview = false }
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard canPresent, model.screen == .main, model.tab == .practice,
                      model.progressSaved, pending == nil, !model.testing else { return }
                let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
                let preferences = UserDefaults.standard
                guard preferences.string(forKey: "lastReviewVersion") != version else { return }
                preferences.set(version, forKey: "lastReviewVersion")
                requestReview()
            }
            .task { await model.observePurchases() }
            .task { await model.updateEntitlement() }
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active { model.syncWidgetPractice() }
                model.setStatus(active: phase == .active && widgetRoute == nil)
            }
        }
    }
}
