import SwiftUI
import WidgetKit
import XCTest
@testable import DailyBrief

@MainActor
final class BriefTests: XCTestCase {
    struct Case: Decodable { var actions: [String: Action]; var scores: [String: Double]; var today: [String: [String]] }
    let now = Date(timeIntervalSince1970: 1_798_545_600)
    var folder: URL!

    override func setUp() async throws {
        folder = .temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    func data(_ name: String) throws -> Data { try Data(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"))) }
    func feed() throws -> Feed { try FeedClient.decode(data("demo-feed")) }
    func model() throws -> BriefModel {
        let now = now
        return BriefModel(file: LibraryFile(url: folder.appending(path: "library.json")), demo: try feed(), now: { now })
    }

    func testRankingMatchesTheSite() throws {
        let feed = try feed(), papers = feed.items.filter { !$0.isRecall }
        let cases = try JSONDecoder().decode([Case].self, from: data("ranking-cases"))
        XCTAssertEqual(cases.count, 3)
        for c in cases {
            let weights = Ranking.learn(papers.compactMap { p in c.actions[p.id].map { (p, $0) } })
            let scores = Dictionary(uniqueKeysWithValues: papers.map { ($0.id, Ranking.score($0, weights: weights)) })
            for (id, expected) in c.scores { XCTAssertEqual(try XCTUnwrap(scores[id]), expected, accuracy: 0.011, id) }
            XCTAssertEqual(c.today.count, 3)
            for (audience, expected) in c.today {
                XCTAssertEqual(Ranking.today(for: try XCTUnwrap(Audience(rawValue: audience)), papers, score: scores, groups: feed.groups, now: now).map(\.id), expected, audience)
            }
        }
    }

    func testChosenTopicRanksHigher() throws {
        let m = try model(), before = m.week(.both).firstIndex { $0.topic == "LVAD and shock" }
        m.toggleTopic("LVAD and shock")
        XCTAssertLessThan(try XCTUnwrap(m.week(.both).firstIndex { $0.topic == "LVAD and shock" }), try XCTUnwrap(before))
    }

    func testSideTabsAddSharedPapersAndKeepRoomForTheirOwn() throws {
        let m = try model()
        XCTAssertTrue(m.week(.both).allSatisfy { $0.audience == "both" && $0.forSurgeon != nil && $0.forCardiologist != nil })
        for (side, other) in [(Audience.surgery, "cardiology"), (.cardiology, "surgery")] {
            for (list, most) in [(m.today(side), 5), (m.week(side), 7)] {
                XCTAssertFalse(list.contains { $0.audience == other })
                let shared = list.count { $0.audience == "both" }
                XCTAssertTrue(shared > 0 && shared <= most && shared < list.count, "\(side) \(shared) of \(list.count)")
            }
        }
        XCTAssertFalse(m.topic("LVAD and shock", .surgery).isEmpty, "A surgeon finds LVAD papers without leaving Cardiac Surgery")
        XCTAssertTrue(m.topics(.cardiology).contains("Aortic valve"))
    }

    func testOnlyANewClassOneRecallAlerts() throws {
        var feed = try feed()
        let one = try XCTUnwrap(RecallAlerts.classOne(feed).first), entered = try XCTUnwrap(Day.date(one.entered))
        XCTAssertEqual(RecallAlerts.classOne(feed).count, 1, "The Class II recall raises none")
        XCTAssertEqual(RecallAlerts.new(in: feed, seen: [], now: entered).map(\.id), [one.id])
        XCTAssertTrue(RecallAlerts.new(in: feed, seen: [one.id], now: entered).isEmpty)
        XCTAssertTrue(RecallAlerts.new(in: feed, seen: [], now: entered + 31 * Day.seconds).isEmpty, "Old recalls are not news")
        let note = RecallAlerts.content(one)
        XCTAssertFalse(note.body.isEmpty || note.body.hasPrefix("Class I"))
        feed.items.removeAll(where: \.isRecall)
        XCTAssertTrue(RecallAlerts.new(in: feed, seen: [], now: entered).isEmpty)
    }

    func testFollowedMeetingsListTheirDeadlinesInOrder() throws {
        let m = try model()
        XCTAssertGreaterThan(m.meetings.count, 10)
        XCTAssertTrue(m.due.isEmpty)
        m.toggleMeeting("europcr-2027")
        m.toggleMeeting("sts-2027")
        XCTAssertEqual(m.due.map(\.deadline.date), ["2027-01-11", "2027-01-12", "2027-01-25", "2027-02-10"])
        m.setDeadlineKind(Meeting.submission, on: false)
        XCTAssertEqual(m.due.map(\.meeting.name), ["STS", "EuroPCR"])
        XCTAssertEqual(try model().library.meetings, ["europcr-2027", "sts-2027"], "Following survives a restart")
        XCTAssertEqual(m.overlaps(try XCTUnwrap(m.meeting("aats-2027"))).map(\.name), ["SCAI"])
        XCTAssertEqual(m.meeting("sts-2027")?.dates, "Jan 28 to 31")
    }

    func testRemindersComeTwoWeeksAndTwoDaysBefore() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let meetings = try XCTUnwrap(try feed().meetings), both: Set = [Meeting.registration, Meeting.submission]
        let plans = MeetingReminders.plan(meetings, following: ["europcr-2027"], kinds: both, now: now, calendar: calendar)
        let days = plans.map { plan in [Calendar.Component.month, .day, .hour].map { calendar.component($0, from: plan.at) } }
        XCTAssertEqual(days, [[1, 9, 9], [1, 11, 9], [1, 23, 9], [1, 27, 9], [2, 8, 9]], "January 11 is under two weeks away, so only its second reminder is left")
        XCTAssertEqual(plans[0].body, "Abstracts close: Jan 11, in two days. Confirm on the official page.")
        XCTAssertEqual(MeetingReminders.meeting(from: plans[0].id), "europcr-2027")
        XCTAssertNil(MeetingReminders.meeting(from: Reminder.id))
        XCTAssertTrue(MeetingReminders.plan(meetings, following: [], kinds: both, now: now).isEmpty)
        XCTAssertLessThanOrEqual(MeetingReminders.plan(meetings, following: Set(meetings.map(\.id)), kinds: both, now: now).count, MeetingReminders.most)
    }

    func testDaysLeftCountsCalendarDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let late = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 11, hour: 23, minute: 30)))
        XCTAssertEqual([Day.left("2027-01-11", now: late, calendar), Day.left("2027-01-12", now: late, calendar), Day.left("2027-01-10", now: late, calendar)], [0, 1, -1])
    }

    func testAFeedWithoutMeetingsStillOpens() throws {
        let feed = try FeedClient.decode(Data(#"{"version":2,"journals":[],"items":[]}"#.utf8))
        XCTAssertNil(feed.meetings)
    }

    func testTheAppBringsItsOwnMeetingsUntilTheSiteSendsThem() throws {
        var feed = try feed()
        feed.meetings = nil
        let m = BriefModel(file: LibraryFile(url: folder.appending(path: "library.json")), demo: feed, now: { [now] in now })
        XCTAssertGreaterThan(m.meetings.count, 10)
        XCTAssertEqual(m.past.map(\.id), ["aha-2026", "tct-2026", "esc-2026"], "The latest first")
        XCTAssertTrue(m.past.flatMap(\.lateBreaking).allSatisfy { $0.item == nil })
    }

    func testLateBreakingResearchIsListedDuringAndAfterAMeeting() throws {
        let m = try model(), tct = try XCTUnwrap(m.meeting("tct-2026"))
        XCTAssertEqual(tct.lateBreaking.count, 28)
        XCTAssertEqual(tct.lateBreaking.count(where: \.isOut), 12)
        let paper = try XCTUnwrap(tct.lateBreaking.first { $0.trial == "SIMPLAAFY" })
        XCTAssertEqual(paper.link?.absoluteString, "https://doi.org/10.1001/jama.2026.21361")
        XCTAssertNotNil(try XCTUnwrap(m.item(try XCTUnwrap(paper.item))).summary)
        XCTAssertNotNil(Day.timestamp(paper.at))
        XCTAssertTrue(m.underWay.isEmpty)
        XCTAssertFalse(m.meetings.contains { $0.id == tct.id }, "Over, so not among the coming meetings")
        let during = BriefModel(file: LibraryFile(url: folder.appending(path: "library.json")), demo: try feed(), now: { Date(timeIntervalSince1970: 1_793_653_200) })
        XCTAssertEqual(during.underWay.map(\.id), ["tct-2026"])
        XCTAssertEqual(during.past.map(\.id), ["esc-2026"])
    }

    func testAReminderOpensItsMeeting() throws {
        let m = try model()
        m.openMeeting("tct-2027")
        XCTAssertEqual(m.tab, .meetings)
        XCTAssertEqual(m.requested, "tct-2027")
    }

    func testATappedRecallOpensIt() throws {
        let m = try model(), id = try XCTUnwrap(m.recalls.first).id
        m.tab = .saved
        m.openRecall(id)
        XCTAssertEqual(m.tab, .team)
        XCTAssertEqual(m.requested, id)
    }

    func testAJournalSwitchedOffLeavesTheListsButNotSavedOrAlerts() throws {
        let m = try model(), paper = try XCTUnwrap(m.today(.both).first), shelf = try XCTUnwrap(paper.shelf), alerts = m.alerts(.both).map(\.id)
        m.set(.save, for: paper)
        m.setJournals(m.journals.map(\.id), on: false)
        XCTAssertTrue(m.today(.both).isEmpty && m.week(.surgery).isEmpty && m.journal(nil).isEmpty && m.topics(.cardiology).isEmpty)
        XCTAssertEqual(m.saved.map(\.id), [paper.id])
        XCTAssertEqual(m.alerts(.both).map(\.id), alerts)
        m.setJournals([shelf], on: true)
        XCTAssertEqual(Set(m.week(.both).compactMap(\.shelf)), [shelf])
        let again = try model()
        XCTAssertEqual(again.journalsOn.map(\.id), [shelf], "The choice survives a restart")
    }

    func testAllNineCardiologyJournalsAreOffered() throws {
        XCTAssertEqual(try model().journals.filter { $0.group == "Cardiology" }.count, 9)
    }

    func testALibraryFromTheSurgeryOnlyVersionStillOpens() throws {
        let old = #"{"entries":{"pm1":{"item":{"id":"pm1","kind":"paper","title":"Old","authors":["A B"],"journal":"Ann Thorac Surg","shelf":"Annals","entered":"2026-12-20","topic":"MCS and ECMO","design":"Cohort","why":"It matters.","url":"https://pubmed.ncbi.nlm.nih.gov/1/","score":50},"action":"save","at":0}},"notes":{"pm1":"Keep"},"read":["pm1"],"topics":["Valve surgery","MCS and ECMO","Quality and outcomes","Coronary"]}"#
        let file = LibraryFile(url: folder.appending(path: "library.json"))
        try Data(old.utf8).write(to: file.url)
        let library = file.load()
        XCTAssertEqual(library.saved.map(\.title), ["Old"])
        XCTAssertEqual(library.saved.first?.why, "It matters.")
        XCTAssertEqual(library.notes["pm1"], "Keep")
        XCTAssertEqual(library.topics, ["Aortic valve", "Mitral and tricuspid", "LVAD and shock", "Coronary"])
        XCTAssertTrue(library.journalsOff.isEmpty && library.meetings.isEmpty)
        XCTAssertEqual(library.deadlineKinds.count, 2)
        XCTAssertEqual(library.side, .surgery)
    }

    func testTheFridayReminderOpensTheWeek() throws {
        let m = try model()
        m.tab = .saved
        m.openFridayReview()
        XCTAssertEqual(m.tab, .team)
        XCTAssertEqual(m.picks[.both], .week)
    }

    func testSkipHidesAndUndoRestores() throws {
        let m = try model(), top = try XCTUnwrap(m.today(.both).first)
        m.set(.skip, for: top)
        XCTAssertFalse((m.today(.both) + m.week(.both) + m.topic(top.topic, .both) + m.journal(nil)).contains { $0.id == top.id })
        m.undo(top.id)
        XCTAssertEqual(m.today(.both).first?.id, top.id)
    }

    func testADismissedAlertLeavesTheTopButStaysFindable() throws {
        let m = try model(), alerts = m.alerts(.both), recall = alerts[0], paper = alerts[1]
        m.dismissAlert(recall)
        m.dismissAlert(paper)
        for tab in [Audience.both, .surgery, .cardiology] { XCTAssertFalse(m.alerts(tab).contains { [recall.id, paper.id].contains($0.id) }) }
        XCTAssertTrue(m.recalls.contains { $0.id == recall.id }, "Still under FDA recalls")
        XCTAssertFalse(m.today(.both).contains { $0.id == paper.id }, "Does not come back as a numbered paper")
        XCTAssertTrue(m.topic(paper.topic, .both).contains { $0.id == paper.id })
        XCTAssertTrue(m.library.weights.isEmpty, "Dismissing does not change the ranking")
        XCTAssertEqual(try model().alerts(.both).map(\.id), [alerts[2].id], "Kept after a restart")
        m.undo(recall.id)
        XCTAssertEqual(m.alerts(.both).map(\.id), [recall.id, alerts[2].id])
    }

    func testSavesNotesAndReadMarksSurviveARestart() throws {
        let first = try model(), top = try XCTUnwrap(first.today(.both).first)
        first.set(.save, for: top)
        first.setNote("Discuss at conference", for: top.id)
        first.setRead(true, top.id)
        let second = try model()
        XCTAssertEqual(second.saved.map(\.id), [top.id])
        XCTAssertEqual(second.note(top.id), "Discuss at conference")
        XCTAssertTrue(second.isRead(top.id))
    }

    func testAnUnreadableLibraryIsSetAsideNotErased() throws {
        let file = LibraryFile(url: folder.appending(path: "library.json"))
        try Data("not json".utf8).write(to: file.url)
        XCTAssertEqual(file.load(), Library())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path()).filter { $0.contains("unreadable") }.count, 1)
    }

    func testRecallsShowFDAWordingAndClassOneRaisesAnAlert() throws {
        let m = try model()
        XCTAssertEqual(m.recalls.count, 2)
        XCTAssertTrue(m.recalls.allSatisfy { $0.notice != nil })
        let alerts = m.alerts(.both)
        XCTAssertEqual(alerts.map(\.isRecall), [true, false, false], "The recall leads, although it is the oldest")
        XCTAssertTrue(try XCTUnwrap(m.alerts(.cardiology).first).isRecall, "Recalls lead every tab")
        XCTAssertTrue(try XCTUnwrap(m.alerts(.surgery).first).isRecall)
        XCTAssertEqual(alerts[0].alertLine, "Alert · FDA Class I recall, the most serious type")
        XCTAssertEqual(alerts[1].alertLine, "AI alert · Could change practice")
        let scores = alerts.dropFirst().map(\.score)
        XCTAssertEqual(scores, scores.sorted(by: >))
        XCTAssertFalse(m.today(.both).contains { p in alerts.contains { $0.id == p.id } })
    }

    func testOfflineKeepsTheLastBrief() async throws {
        let cache = folder.appending(path: "feed.json")
        try data("demo-feed").write(to: cache)
        let client = FeedClient(url: URL(string: "https://127.0.0.1:9/none"), cache: cache)
        let m = BriefModel(client: client, file: LibraryFile(url: folder.appending(path: "library.json")), now: { [now] in now })
        await m.refresh()
        XCTAssertFalse(m.today(.both).isEmpty)
        XCTAssertNotNil(m.problem)
    }

    func testANewerFeedAsksForAnUpdate() {
        XCTAssertThrowsError(try FeedClient.decode(Data(#"{"version":3}"#.utf8))) { XCTAssertEqual($0 as? FeedError, .newer) }
    }

    func testACopyCachedByTheSurgeryOnlyVersionIsNotReadAsTooNew() {
        XCTAssertThrowsError(try FeedClient.decode(Data(#"{"version":1,"items":[]}"#.utf8))) { XCTAssertEqual($0 as? FeedError, .unavailable) }
    }

    func testTimestampsWithMicroseconds() { XCTAssertNotNil(Day.timestamp("2026-12-26T09:07:05.736123+00:00")) }
    func testReminderIsOnFriday() { XCTAssertEqual(Reminder.components(minutes: 450), DateComponents(hour: 7, minute: 30, weekday: 6)) }

    func testLinksOpenTheRightPlace() throws {
        let m = try model()
        m.open(URL(string: "dailybrief://cardiology")!)
        XCTAssertEqual(m.tab, .specialty)
        XCTAssertEqual(m.library.side, .cardiology)
        XCTAssertEqual(try model().library.side, .cardiology, "The side survives a restart")
        m.open(URL(string: "dailybrief://meetings")!)
        XCTAssertEqual(m.tab, .meetings)
        m.open(URL(string: "dailybrief://paper/pm43236748")!)
        XCTAssertEqual(m.tab, .team)
        XCTAssertEqual(m.requested, "pm43236748")
    }

    func testFontsAreInstalled() {
        for name in ["Archivo-Bold", "Archivo-ExtraBold", "InstrumentSans-Regular", "InstrumentSans-SemiBold", "InstrumentSans-Bold"] { XCTAssertNotNil(UIFont(name: name, size: 12), name) }
    }

    func testSharedPapersCarryTheAppLinkOnceItExists() throws {
        let item = try XCTUnwrap(try model().today(.both).first), store = URL(string: "https://apps.apple.com/app/id1")
        XCTAssertTrue(SharedText.text(item, store: store).hasSuffix("https://apps.apple.com/app/id1"))
        XCTAssertTrue(SharedText.text(item, store: nil).hasSuffix("via \(AppInfo.name)"))
    }

    func testSharedTextHasTheTakeawayAndThePaperLink() throws {
        let items = try feed().items
        let paper = try XCTUnwrap(items.first { !$0.isRecall && $0.summary != nil }), text = SharedText.text(paper, store: nil)
        XCTAssertTrue(text.hasPrefix(paper.title))
        for part in [SharedText.short(paper.summary!) + " (AI summary)", paper.journal, try XCTUnwrap(paper.fullTextURL).absoluteString] { XCTAssertTrue(text.contains(part), part) }
        let recall = try XCTUnwrap(items.first(where: \.isRecall)), notice = SharedText.text(recall, store: nil)
        XCTAssertFalse(notice.contains("AI summary"))
        XCTAssertTrue(notice.contains(try XCTUnwrap(recall.fullTextURL).absoluteString))
    }

    func testSharedTakeawayDropsOnlyStatisticsThatAreSafeToDrop() {
        XCTAssertEqual(SharedText.short("Therapy reduced graft occlusion (RR 0.67, 95% CI 0.54-0.84) but increased major bleeding (4.7% vs 2.1%; RR 1.60, 95% CI, 1.19–2.15) without fewer deaths."),
                       "Therapy reduced graft occlusion but increased major bleeding without fewer deaths.")
        XCTAssertEqual(SharedText.short("Prophylactic LAAO was associated with fewer thromboembolic events after isolated mitral repair (6.2% vs 8.8%, aSDHR 0.78, 95% CI 0.65-0.94), but not after CABG (aSDHR 1.04) or AVR (aSDHR 0.83, 95% CI 0.69-1.00), with similar survival."),
                       "Prophylactic LAAO was associated with fewer thromboembolic events after isolated mitral repair, but not after CABG or AVR, with similar survival.")
        for kept in ["Mortality was 62.5% versus 46.0% (HR 1.65, 95% CI 0.93-2.92).", "Success was 85.2% versus 94.4% (p = 0.63).", "The change was small (SMD -0.12, 95% CI -0.38 to 0.15).",
                     "Bleeding fell (RR 0.50) in patients under 70 (HR 0.98, 95% CI 0.80-1.20).", "HALT occurred in 7 of 30 patients (23%).", "Renal perfusion pressure (MAP minus CVP) tracked with AKI (OR 1.40).",
                     "Risk rose with age (OR 1.24 per 10-point increase)."] { XCTAssertEqual(SharedText.short(kept), kept) }
    }

    func testAPaperWithoutATakeawaySharesTheRest() throws {
        var paper = try XCTUnwrap(try feed().items.first { !$0.isRecall })
        paper.title = "A title"; paper.journal = "Ann Thorac Surg"; paper.published = "2026-12-03"; paper.doi = "10.1016/j.x"; paper.summary = "It worked."
        XCTAssertEqual(SharedText.text(paper, store: nil), "A title\n\nIt worked. (AI summary)\n\nAnn Thorac Surg, Dec 2026\nhttps://doi.org/10.1016/j.x\n\nvia \(AppInfo.name)")
        paper.summary = nil
        XCTAssertTrue(SharedText.text(paper, store: nil).hasPrefix(paper.title + "\n\n" + paper.journal))
        XCTAssertFalse(SharedText.text(paper, store: nil).contains("AI summary"))
    }

    func testRatingIsAskedOnceAfterSeveralSaves() {
        XCTAssertFalse(RootView.shouldAskForRating(saved: 4, asked: false))
        XCTAssertTrue(RootView.shouldAskForRating(saved: 5, asked: false))
        XCTAssertFalse(RootView.shouldAskForRating(saved: 9, asked: true))
    }

    func testWidgetsDraw() throws {
        let items = try model().today(.both)
        for (family, name, size) in [(WidgetFamily.systemSmall, "small", CGSize(width: 170, height: 170)), (.systemMedium, "medium", CGSize(width: 364, height: 170)), (.systemLarge, "large", CGSize(width: 364, height: 382))] {
            let face = WidgetFace(items: items, family: family).padding(16).frame(width: size.width, height: size.height).background(Ink.paper)
            let renderer = ImageRenderer(content: face)
            renderer.scale = 3
            let png = try XCTUnwrap(renderer.uiImage?.pngData())
            if let folder = ProcessInfo.processInfo.environment["SHOTS"] { try png.write(to: URL(filePath: folder).appending(path: "widget-\(name).png")) }
        }
    }
}
