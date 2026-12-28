import XCTest

/// Walks through the app as a reader would and keeps a picture of each screen.
@MainActor
final class ScreensTests: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() async throws { continueAfterFailure = false }
    /// Leaves nothing running: on a slow Mac, the next launch can fail to stop an app still in front.
    override func tearDown() async throws {
        XCUIDevice.shared.press(.home)
        app?.terminate()
        _ = app?.wait(for: .notRunning, timeout: 30)
    }

    private func launch(_ extra: [String] = [], welcomed: Bool = true, look: String = "Light") {
        app = XCUIApplication()
        app.launchArguments = ["-demo", "-welcomed", welcomed ? "YES" : "NO", "-look", look] + extra
        app.launch()
    }
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let picture = XCUIScreen.main.screenshot()
        let kept = XCTAttachment(screenshot: picture)
        kept.name = name; kept.lifetime = .keepAlways
        add(kept)
        if let folder = ProcessInfo.processInfo.environment["SHOTS"] {
            try? picture.pngRepresentation.write(to: URL(filePath: folder).appending(path: "\(name).png"))
        }
    }
    private func tab(_ name: String) { app.buttons[name].firstMatch.tap() }
    private var papers: XCUIElementQuery { app.buttons.matching(identifier: "paper") }

    func testReadSaveNoteAndFindAgain() {
        launch()
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        shot("1-today")
        let alerts = app.buttons["all-alerts"]
        XCTAssertEqual(alerts.label, "All 4 alerts")
        alerts.tap()
        XCTAssertEqual(alerts.label, "Show fewer alerts")
        shot("12-all-alerts")
        alerts.tap()
        XCTAssertEqual(alerts.label, "All 4 alerts")
        papers.firstMatch.tap()
        let save = app.buttons["save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        let note = app.descendants(matching: .any)["note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        shot("2-paper")
        app.swipeUp()
        note.tap()
        note.typeText("Raise at the next program meeting")
        shot("3-note")
        app.terminate()

        launch(["-keep"])
        tab("Saved")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'program meeting' OR value CONTAINS 'program meeting'")).firstMatch.waitForExistence(timeout: 5))
        shot("4-saved")
    }

    func testQuizAfterReading() {
        launch()
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        papers.firstMatch.tap()
        let start = app.buttons["quiz-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        shot("13-quiz-offer")
        start.tap()
        let right = app.buttons["option-0-2"], wrong = app.buttons["option-1-1"]
        XCTAssertTrue(right.waitForExistence(timeout: 5))
        right.tap()
        XCTAssertTrue(app.staticTexts["quiz-result-0"].waitForExistence(timeout: 5))
        shot("14-quiz-right")
        wrong.tap()
        XCTAssertTrue(app.staticTexts["quiz-score"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["quiz-score"].label, "1 of 2 right")
        app.swipeUp()
        shot("15-quiz-done")
    }

    func testEveryTabAndSettings() {
        launch()
        for (i, name) in ["Week", "Topics", "Journals"].enumerated() {
            tab(name)
            XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 5), name)
            shot("\(i + 5)-\(name.lowercased())")
        }
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        shot("8-settings")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["How it works"].firstMatch.waitForExistence(timeout: 5))
        shot("11-how-it-works")
    }

    func testFridayReminderAsksThenTurnsOn() {
        launch()
        app.buttons["Settings"].firstMatch.tap()
        let toggle = app.switches["Remind me to read on Fridays"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 20))
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 10) { allow.tap() }
        XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2) // a refused reminder switches itself back off
        XCTAssertEqual(toggle.value as? String, "1")
        shot("10-reminder")
    }

    func testWelcomeThenDark() {
        launch(welcomed: false)
        XCTAssertTrue(app.buttons["Start reading"].waitForExistence(timeout: 20))
        shot("0-welcome")
        app.terminate()
        launch(look: "Dark")
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        shot("9-today-dark")
    }
}
