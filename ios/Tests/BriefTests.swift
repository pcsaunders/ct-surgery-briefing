import SwiftUI
import WidgetKit
import XCTest
@testable import DailyBrief

@MainActor
final class BriefTests: XCTestCase {
    struct Case: Decodable { var actions: [String: Action]; var scores: [String: Double]; var today: [String] }
    let now = Date(timeIntervalSince1970: 1_798_286_400)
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
        let papers = try feed().items.filter { !$0.isRecall }
        let cases = try JSONDecoder().decode([Case].self, from: data("ranking-cases"))
        XCTAssertEqual(cases.count, 3)
        for c in cases {
            let weights = Ranking.learn(papers.compactMap { p in c.actions[p.id].map { (p, $0) } })
            let scores = Dictionary(uniqueKeysWithValues: papers.map { ($0.id, Ranking.score($0, weights: weights)) })
            for (id, expected) in c.scores { XCTAssertEqual(try XCTUnwrap(scores[id]), expected, accuracy: 0.011, id) }
            XCTAssertEqual(Ranking.today(papers, score: scores, now: now).map(\.id), c.today)
        }
    }

    func testChosenTopicRanksHigher() throws {
        let m = try model(), before = m.week.firstIndex { $0.topic == "Arrhythmia surgery" }
        m.toggleTopic("Arrhythmia surgery")
        XCTAssertLessThan(try XCTUnwrap(m.week.firstIndex { $0.topic == "Arrhythmia surgery" }), try XCTUnwrap(before))
    }

    func testSkipHidesAndUndoRestores() throws {
        let m = try model(), top = try XCTUnwrap(m.today.first)
        m.set(.skip, for: top)
        XCTAssertFalse((m.today + m.week + m.topic(top.topic) + m.journal(nil)).contains { $0.id == top.id })
        m.undoSkip(top.id)
        XCTAssertEqual(m.today.first?.id, top.id)
    }

    func testSavesNotesAndReadMarksSurviveARestart() throws {
        let first = try model(), top = try XCTUnwrap(first.today.first)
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
        XCTAssertEqual(m.alerts.map(\.isRecall), [true, false, false, false], "The recall leads, although it is the oldest")
        XCTAssertEqual(m.alerts[0].alertLine, "Alert · FDA Class I recall, the most serious type")
        XCTAssertEqual(m.alerts[1].alertLine, "AI alert · Could change practice")
        let scores = m.alerts.dropFirst().map(\.score)
        XCTAssertEqual(scores, scores.sorted(by: >))
        XCTAssertFalse(m.today.contains { p in m.alerts.contains { $0.id == p.id } })
    }

    func testOfflineKeepsTheLastBrief() async throws {
        let cache = folder.appending(path: "feed.json")
        try data("demo-feed").write(to: cache)
        let client = FeedClient(url: URL(string: "https://127.0.0.1:9/none"), cache: cache)
        let m = BriefModel(client: client, file: LibraryFile(url: folder.appending(path: "library.json")), now: { [now] in now })
        await m.refresh()
        XCTAssertFalse(m.today.isEmpty)
        XCTAssertNotNil(m.problem)
    }

    func testANewerFeedAsksForAnUpdate() {
        XCTAssertThrowsError(try FeedClient.decode(Data(#"{"version":2}"#.utf8))) { XCTAssertEqual($0 as? FeedError, .newer) }
    }

    func testTimestampsWithMicroseconds() { XCTAssertNotNil(Day.timestamp("2026-12-26T09:07:05.736123+00:00")) }
    func testReminderIsOnFriday() { XCTAssertEqual(Reminder.components(minutes: 450), DateComponents(hour: 7, minute: 30, weekday: 6)) }

    func testLinksOpenTheRightPlace() throws {
        let m = try model()
        m.open(URL(string: "dailybrief://week")!)
        XCTAssertEqual(m.tab, .week)
        m.open(URL(string: "dailybrief://paper/pm43236748")!)
        XCTAssertEqual(m.tab, .today)
        XCTAssertEqual(m.requested, "pm43236748")
    }

    func testFontsAreInstalled() {
        for name in ["Archivo-Bold", "Archivo-ExtraBold", "InstrumentSans-Regular", "InstrumentSans-SemiBold", "InstrumentSans-Bold"] { XCTAssertNotNil(UIFont(name: name, size: 12), name) }
    }

    func testSharedPapersCarryTheAppLinkOnceItExists() throws {
        let item = try XCTUnwrap(try model().today.first), store = URL(string: "https://apps.apple.com/app/id1")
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
        let items = try model().today
        for (family, name, size) in [(WidgetFamily.systemSmall, "small", CGSize(width: 170, height: 170)), (.systemMedium, "medium", CGSize(width: 364, height: 170)), (.systemLarge, "large", CGSize(width: 364, height: 382))] {
            let face = WidgetFace(items: items, family: family).padding(16).frame(width: size.width, height: size.height).background(Ink.paper)
            let renderer = ImageRenderer(content: face)
            renderer.scale = 3
            let png = try XCTUnwrap(renderer.uiImage?.pngData())
            if let folder = ProcessInfo.processInfo.environment["SHOTS"] { try png.write(to: URL(filePath: folder).appending(path: "widget-\(name).png")) }
        }
    }
}
