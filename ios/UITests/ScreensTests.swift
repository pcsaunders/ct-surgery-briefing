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

    private func launch(_ extra: [String] = [], welcomed: Bool = true, look: String = "Light", size: String? = "Auto") {
        app = XCUIApplication()
        app.launchArguments = ["-demo", "-welcomed", welcomed ? "YES" : "NO", "-look", look] + (size.map { ["-textSize", $0] } ?? []) + extra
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
    /// Scrolls the list itself. On iPad a swipe on the app lands on the page beside the list.
    private func scrollList() {
        let at = { [app = app!] y in app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: y)) }
        at(0.75).press(forDuration: 0.05, thenDragTo: at(0.35))
    }
    private var papers: XCUIElementQuery { app.buttons.matching(identifier: "paper") }

    func testReadSaveNoteAndFindAgain() {
        launch()
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        shot("1-heart-team")
        let alerts = app.buttons["all-alerts"]
        XCTAssertEqual(alerts.label, "All 3 alerts")
        alerts.tap()
        XCTAssertEqual(alerts.label, "Show fewer alerts")
        shot("12-all-alerts")
        alerts.tap()
        XCTAssertEqual(alerts.label, "All 3 alerts")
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

    func testDismissAnAlert() {
        launch()
        let crosses = app.buttons.matching(identifier: "dismiss-alert")
        XCTAssertTrue(crosses.firstMatch.waitForExistence(timeout: 20))
        shot("24-alerts-with-dismiss")
        crosses.firstMatch.tap()
        XCTAssertTrue(app.buttons["Undo"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["all-alerts"].exists, "Two alerts are left, so there is nothing to unfold")
        shot("25-alert-dismissed")
        app.terminate()

        launch(["-keep"])
        XCTAssertTrue(crosses.firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["all-alerts"].exists)
    }

    /// The front page with nothing in the way: no maker of a recalled device belongs in a store listing.
    func testFrontPageWithEveryAlertDismissed() {
        launch()
        let crosses = app.buttons.matching(identifier: "dismiss-alert")
        XCTAssertTrue(crosses.firstMatch.waitForExistence(timeout: 20))
        for _ in 0..<3 where crosses.firstMatch.waitForExistence(timeout: 5) { crosses.firstMatch.tap() }
        XCTAssertTrue(crosses.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Undo"].firstMatch.waitForNonExistence(timeout: 20))
        XCTAssertTrue(papers.firstMatch.exists)
        shot("30-heart-team-no-alerts")
    }

    func testEveryTabAndSettings() {
        launch()
        tab("Specialty")
        XCTAssertTrue(app.staticTexts["New papers in Cardiac Surgery"].waitForExistence(timeout: 20))
        XCTAssertTrue(papers.firstMatch.exists)
        shot("5-surgery")
        app.buttons["side-cardiology"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["New papers in Cardiology"].waitForExistence(timeout: 5))
        XCTAssertTrue(papers.firstMatch.exists)
        shot("6-cardiology")
        tab("Journals")
        XCTAssertTrue(app.staticTexts["New papers from the last 30 days"].waitForExistence(timeout: 5))
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 5))
        shot("7-journals")
        tab("Specialty")
        XCTAssertTrue(app.staticTexts["New papers in Cardiology"].waitForExistence(timeout: 5), "Specialty keeps the side")
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        shot("8-settings")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["How it works"].firstMatch.waitForExistence(timeout: 5))
        shot("11-how-it-works")
    }

    func testTopicsAndJournals() {
        launch()
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        app.buttons["This week"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["The best of the last seven days"].waitForExistence(timeout: 5))
        shot("13-week")
        app.buttons["Mitral and tricuspid"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Top-ranked papers of the last 14 days"].waitForExistence(timeout: 5))
        shot("14-topic")
        app.buttons["My brief"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        shot("15-my-brief")
        let journal = app.switches["JACC"].firstMatch
        for _ in 0..<5 where !(journal.exists && journal.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(journal.isHittable)
        journal.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(journal.value as? String, "0")
        shot("17-journal-choice")
    }

    func testSendToAColleague() {
        launch()
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        papers.firstMatch.tap()
        let send = app.buttons["send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        send.tap()
        XCTAssertTrue(app.descendants(matching: .any)["ActivityListView"].firstMatch.waitForExistence(timeout: 20))
        shot("16-send")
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

    func testCardiacSurgeryHasLVADPapers() {
        launch()
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        tab("Specialty")
        XCTAssertTrue(app.staticTexts["New papers in Cardiac Surgery"].waitForExistence(timeout: 20))
        app.buttons["LVAD and shock"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Top-ranked papers of the last 14 days"].waitForExistence(timeout: 5))
        XCTAssertTrue(papers.firstMatch.exists)
        shot("18-surgery-lvad")
    }

    func testRecallAlertsTurnOn() {
        launch()
        app.buttons["Settings"].firstMatch.tap()
        let toggle = app.switches["Alert me to FDA Class I recalls"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 20))
        if toggle.value as? String == "1" { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() }
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 10) { allow.tap() }
        Thread.sleep(forTimeInterval: 2) // a refused alert switches itself back off
        XCTAssertEqual(toggle.value as? String, "1")
        shot("19-recall-alerts")
    }

    func testFollowAMeeting() {
        launch()
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        tab("Meetings")
        let follow = app.buttons["Follow EuroPCR"].firstMatch
        XCTAssertTrue(app.buttons["Follow STS"].firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<5 where !(follow.exists && follow.isHittable) { app.swipeUp(velocity: .slow) }
        follow.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        // The deadlines now appear above the list and can push the followed meeting below the screen, where the list drops it.
        let following = app.buttons["Following EuroPCR"].firstMatch
        for _ in 0..<3 where !following.waitForExistence(timeout: 5) { scrollList() }
        XCTAssertTrue(following.exists)
        for _ in 0..<3 { app.swipeDown() }
        shot("20-meetings")
        app.buttons["Heart Team"].firstMatch.tap()
        let notice = app.buttons["deadline-notice"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        shot("21-deadline-notice")
        notice.tap()
        XCTAssertTrue(app.staticTexts["EuroPCR 2027"].waitForExistence(timeout: 5))
        shot("22-meeting")
        app.buttons["add-to-calendar"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 3)
        shot("23-calendar")
    }

    func testLateBreakingResearch() {
        launch()
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        tab("Meetings")
        let past = app.buttons["studies-tct-2026"].firstMatch
        XCTAssertTrue(past.waitForExistence(timeout: 5))
        shot("26-meetings-with-research")
        past.tap()
        XCTAssertTrue(app.staticTexts["TCT 2026"].waitForExistence(timeout: 5))
        shot("27-research")
        app.buttons["Nov 2"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["SIMPLAAFY"].firstMatch.waitForExistence(timeout: 5))
        let read = app.buttons["Read summary"].firstMatch
        for _ in 0..<4 where !read.isHittable { app.swipeUp(velocity: .slow) }
        shot("28-research-summary")
        read.tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
        app.terminate()

        launch(["-tct"])
        let notice = app.buttons["studies-notice"]
        XCTAssertTrue(notice.waitForExistence(timeout: 20))
        shot("29-meeting-is-on")
        notice.tap()
        XCTAssertTrue(app.staticTexts["TCT 2026"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["PROGRESS"].firstMatch.waitForExistence(timeout: 5), "Opens on the current day")
    }

    func testTextSize() {
        launch(size: nil) // a size given at launch would win over the one picked here
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        app.buttons["Settings"].firstMatch.tap()
        let standard = app.buttons["Standard"].firstMatch, largest = app.buttons["Largest"].firstMatch
        XCTAssertTrue(standard.waitForExistence(timeout: 5))
        standard.tap()
        shot("31-text-size")
        let before = app.staticTexts["Text size"].firstMatch.frame.height
        largest.tap()
        XCTAssertTrue(largest.waitForExistence(timeout: 5))
        shot("32-text-size-largest")
        XCTAssertGreaterThan(app.staticTexts["Text size"].firstMatch.frame.height, before, "The settings grow as well")
        app.buttons["Auto"].firstMatch.tap() // the first Auto is the text size
        app.terminate()

        launch(size: "Largest")
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        shot("33-heart-team-largest")
        papers.firstMatch.tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 5))
        shot("34-paper-largest")
        app.terminate()

        launch(size: "Largest")
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        tab("Meetings")
        XCTAssertTrue(app.buttons["studies-aha-2026"].firstMatch.waitForExistence(timeout: 5))
        shot("35-meetings-largest")
        tab("Specialty")
        XCTAssertTrue(app.buttons["side-cardiology"].firstMatch.waitForExistence(timeout: 5))
        shot("36-specialty-largest")
    }

    func testWelcomeThenDark() {
        launch(welcomed: false)
        XCTAssertTrue(app.buttons["Start reading"].waitForExistence(timeout: 20))
        shot("0-welcome")
        app.terminate()
        launch(look: "Dark")
        XCTAssertTrue(papers.firstMatch.waitForExistence(timeout: 20))
        shot("9-heart-team-dark")
    }
}
