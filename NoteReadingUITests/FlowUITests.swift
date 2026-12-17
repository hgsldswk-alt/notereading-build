import XCTest

final class FlowUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        executionTimeAllowance = 600
    }

    private func launch(_ extra: [String] = [], lang: String = "en", reset: Bool = true) {
        app?.terminate()
        app = XCUIApplication()
        let locale = ["en":"en_US", "ja":"ja_JP", "zh-Hans":"zh_CN", "zh-Hant":"zh_TW"]
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(\(lang))",
                               "-AppleLocale", locale[lang] ?? "en_US"] + (reset ? ["-reset"] : []) + extra
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @discardableResult private func visible(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let view = element(id)
        XCTAssertTrue(view.waitForExistence(timeout: 10), id, file: file, line: line)
        return view
    }

    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let view = visible(id, file: file, line: line)
        for _ in 0..<3 where !view.isHittable { app.swipeUp() }
        XCTAssertTrue(view.isHittable, id, file: file, line: line)
        view.tap()
    }

    private func expectLabel(_ id: String, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let view = visible(id, file: file, line: line)
        let condition = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: view)
        XCTAssertEqual(XCTWaiter.wait(for: [condition], timeout: 8), .completed,
                       "\(id) expected \(label)", file: file, line: line)
    }

    private func key(_ pitchClass: Int) {
        let view = visible("key.\(pitchClass)")
        XCTAssertTrue(view.isHittable)
        view.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.81)).tap()
    }

    private func shot(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    func testIncorrectNoteIsSavedThenReviewed() {
        launch()
        tap("onboarding.piano")
        expectLabel("session.progress", "1/10")
        visible("session.staff")
        key(2)
        visible("session.feedback")
        visible("session.next")
        shot("store-en-03-feedback")
        tap("session.next")
        for (offset, pitch) in [2,4,5,7,9,11,0,2,4].enumerated() {
            expectLabel("session.progress", "\(offset + 2)/10")
            key(pitch)
        }
        expectLabel("result.score", "9/10")
        shot("store-en-04-result")
        tap("result.mistakes")
        expectLabel("session.progress", "1/1")
        key(0)
        expectLabel("result.score", "1/1")
        tap("result.home")
        visible("home.start")
        launch(reset: false)
        visible("home.start")
        tap("tab.history")
        let count = visible("history.count")
        XCTAssertTrue(count.label.hasPrefix("11 "), count.label)
        shot("store-en-05-history")
        var answers = 0
        var correct = 0
        for index in 0..<7 {
            let cell = visible("history.day.\(index)")
            let parts = cell.label.split(separator: " ")
            guard let i = parts.firstIndex(of: "answers"), i > 0, i+1 < parts.count,
                  let count = Int(parts[i-1]), let hits = Int(parts[i+1]) else {
                XCTFail("Unreadable day: \(cell.label)"); return
            }
            answers += count
            correct += hits
        }
        XCTAssertEqual(answers, 11)
        XCTAssertEqual(correct, 10)
    }

    func testReviewDemo() {
        launch()
        visible("onboarding.piano"); sleep(3)
        tap("onboarding.piano")
        expectLabel("session.progress", "1/10"); sleep(2)
        key(2)
        visible("session.feedback"); sleep(3)
        tap("session.next")
        for (offset, pitch) in [2,4,5,7,9,11,0,2,4].enumerated() {
            expectLabel("session.progress", "\(offset + 2)/10"); sleep(1)
            key(pitch)
        }
        expectLabel("result.score", "9/10"); sleep(3)
        tap("result.mistakes")                   // practice only the missed note
        expectLabel("session.progress", "1/1"); sleep(2)
        key(0)
        expectLabel("result.score", "1/1"); sleep(2)
        tap("result.home")
        tap("tab.history")
        visible("history.count"); sleep(4)
        app.swipeUp(); sleep(2)
        tap("tab.practice")
        tap("home.recorder"); sleep(1)
        tap("home.start")
        visible("fingering.0"); sleep(3)
        element("fingering.0").tap(); sleep(2)
        tap("session.close")
        tap("tab.decks"); sleep(2)
        tap("deck.share.treble")
        visible("deck.qr.send"); sleep(3)
        closeSheet("Close")                      // #8: swipeDown only scrolled the sheet
        tap("decks.import")
        visible("deck.code"); sleep(3)
        closeSheet("Cancel")
        tap("tab.practice")
        tap("home.settings"); sleep(2)
        tap("settings.premium"); sleep(4)        // upgrade screen only, nothing is bought
        closeSheet("Close")
        closeSheet("Close"); sleep(2)
    }

    func testStoreScreenshots() {
        for lang in ["en","ja","zh-Hans","zh-Hant"] {
            launch(["-storeWidget"], lang: lang)
            visible("store.widget.preview"); sleep(1)
            shot("store-\(lang)-s0-widget")

            launch(lang: lang)
            tap("onboarding.piano")
            expectLabel("session.progress", "1/10"); sleep(1)
            shot("store-\(lang)-s1-practice")
            key(2)
            visible("session.feedback"); sleep(1)
            shot("store-\(lang)-s3-feedback")
            tap("session.next")
            for (offset, pitch) in [2,4,5,7,9,11,0,2,4].enumerated() {
                expectLabel("session.progress", "\(offset + 2)/10")
                key(pitch)
            }
            visible("result.mistakes"); sleep(1)
            shot("store-\(lang)-s4-result")
            tap("result.home")
            tap("tab.history")
            visible("history.count"); sleep(1)
            shot("store-\(lang)-s5-history")
            tap("tab.practice")
            tap("home.recorder"); sleep(1)
            tap("home.start")
            visible("fingering.0"); sleep(1)
            shot("store-\(lang)-s2-recorder")
            tap("session.close")
            if lang == "en" {
                tap("home.settings")
                tap("settings.premium"); sleep(2)
                shot("paid-01-paywall")
                closeSheet("Close")
                closeSheet("Close")
            }
        }
    }

    private func closeSheet(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let query = app.navigationBars.buttons.matching(NSPredicate(format: "label == %@", title))
        XCTAssertTrue(query.firstMatch.waitForExistence(timeout: 8), title, file: file, line: line)
        let button = query.allElementsBoundByIndex.last { $0.isHittable } ?? query.firstMatch
        button.tap(); sleep(1)
    }

    func testMissingAnswerSurvivesRelaunch() {
        launch(["-home"])
        tap("home.start")
        expectLabel("session.progress", "1/10")
        key(2)
        visible("session.next")
        launch(reset: false)
        tap("home.mistakes")
        expectLabel("session.progress", "1/1")
        key(0)
        expectLabel("result.score", "1/1")
    }

    func testRecorderMissStaysARecorderAfterRestartAndHomeModeChange() {
        launch()
        tap("onboarding.recorder")
        expectLabel("session.progress", "1/10")
        let allClosed = "0, 1, 2, 3, 4, 5, 6, 7"
        let choices = (0..<4).map { visible("fingering.\($0)") }
        let wrong = choices.first { ($0.value as? String) != allClosed }
        XCTAssertEqual(choices.filter { ($0.value as? String) == allClosed }.count, 1)
        XCTAssertNotNil(wrong)
        wrong?.tap()
        visible("session.next")
        launch(reset: false)
        tap("home.piano")
        tap("home.mistakes")
        expectLabel("session.progress", "1/1")
        XCTAssertFalse(element("key.0").exists)
        let right = (0..<4).map { visible("fingering.\($0)") }.first { ($0.value as? String) == allClosed }
        XCTAssertNotNil(right)
        right?.tap()
        expectLabel("result.score", "1/1")
        tap("result.home")
        visible("home.start")
        XCTAssertFalse(element("home.mistakes").exists)
    }

    func testFirstRunAndRecorderInFourLanguages() {
        for lang in ["en","ja","zh-Hans","zh-Hant"] {
            launch(lang: lang)
            visible("onboarding.piano")
            shot("store-\(lang)-01-welcome")
            tap("onboarding.recorder")
            visible("session.staff")
            for i in 0..<4 { XCTAssertTrue(visible("fingering.\(i)").isHittable) }
            shot("store-\(lang)-06-recorder")
            tap("session.close")
            visible("home.start")
            tap("tab.practice")
            visible("home.settings")
        }
    }

    func testFreeDeckQRPreviewAndFeedbackWithoutSending() {
        launch(["-home"], lang: "zh-Hans")
        tap("tab.decks")
        tap("deck.share.treble")
        XCTAssertTrue(visible("deck.qr.send").isEnabled)
        XCTAssertTrue(visible("deck.code.send").isEnabled)
        launch(["-home"], lang: "zh-Hans")
        tap("home.settings")
        let contact = visible("settings.feedback")
        XCTAssertTrue(contact.isEnabled)
        XCTAssertTrue(contact.label.contains("2522855586@qq.com"), contact.label)
    }

    func testPracticeOnSmallScreenAndLargeType() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXL"], lang: "ja")
        tap("onboarding.piano")
        expectLabel("session.progress", "1/10")
        for keyID in [0,2,4,5,7,9,11] { XCTAssertTrue(visible("key.\(keyID)").isHittable) }
        shot("store-ja-02-staff")
        key(0)
        expectLabel("session.progress", "2/10")
        tap("session.close")
        visible("home.start")
    }
}
