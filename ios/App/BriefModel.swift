import SwiftUI

enum Tab: String { case team, specialty, journals, meetings, saved }

/// What a paper list shows.
enum Pick: Hashable { case today, week, recalls, topic(String) }

@MainActor @Observable
final class BriefModel {
    struct Toast: Equatable { var text: String; var undo: String? }

    private(set) var feed: Feed?
    private(set) var library: Library { didSet { if library != oldValue { store() } } }
    private(set) var loading = false
    private(set) var problem: String?
    var toast: Toast?
    var tab = Tab.team
    /// What each paper list shows; today's unless something else was picked.
    var picks: [Audience: Pick] = [:]
    /// A paper or meeting asked for from outside: a widget or notification tap.
    var requested: String?
    private(set) var remindersBlocked = false

    @ObservationIgnored let now: () -> Date
    @ObservationIgnored private let client: FeedClient
    @ObservationIgnored private let file: LibraryFile
    @ObservationIgnored private let demo: Feed?
    @ObservationIgnored private var lastFetch: Date?
    @ObservationIgnored private var reminderWork: Task<Void, Never>?

    init(client: FeedClient = FeedClient(), file: LibraryFile = LibraryFile(), demo: Feed? = nil, now: @escaping () -> Date = { .now }) {
        self.client = client
        self.file = file
        self.demo = demo
        self.now = now
        library = file.load()
        feed = demo ?? client.cached()
    }

    // MARK: Loading

    func refresh(force: Bool = false) async {
        guard demo == nil, !loading else { return }
        if !force, let lastFetch, now().timeIntervalSince(lastFetch) < 1800 { return }
        loading = true
        defer { loading = false }
        do {
            feed = try await client.fetch()
            lastFetch = now()
            problem = nil
            if let feed { RecallAlerts.markSeen(feed) } // on screen now, so no notification is needed
            if !library.meetings.isEmpty { syncReminders() } // a deadline may have moved
        } catch is CancellationError {
        } catch let error as URLError {
            if error.code != .cancelled { problem = error.code == .notConnectedToInternet ? "You are offline" : "Could not reach the brief" }
        } catch {
            problem = error.localizedDescription
        }
    }

    var status: String {
        var text = feed?.updatedDate.map { "Updated " + Self.when($0, now: now()) } ?? (loading ? "Loading" : "Not loaded yet")
        if let problem, feed != nil { text = "\(problem). " + text }
        return text
    }
    var stale: Bool {
        guard let updated = feed?.updatedDate else { return problem != nil }
        return now().timeIntervalSince(updated) > 30 * 3600
    }

    static func when(_ date: Date, now: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        let cal = Calendar.current
        if cal.isDate(date, inSameDayAs: now) { return "today at \(time)" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: y) { return "yesterday at \(time)" }
        return "\(date.formatted(.dateTime.month(.abbreviated).day())) at \(time)"
    }

    // MARK: Lists

    private func isOn(_ item: Item) -> Bool { item.shelf.map { !library.journalsOff.contains($0) } ?? true }
    private var papers: [Item] { (feed?.items ?? []).filter { !$0.isRecall && library.action($0.id) != .skip && isOn($0) } }
    private func papers(_ audience: Audience) -> [Item] { papers.filter(audience.includes) }

    private func scores() -> [String: Double] {
        let weights = library.weights, topics = library.topics
        return Dictionary((feed?.items ?? []).map { ($0.id, Ranking.score($0, weights: weights, topics: topics)) }, uniquingKeysWith: { a, _ in a })
    }
    private func ranked(_ items: [Item], days: Int) -> [Item] {
        let s = scores()
        return items.filter { Day.age($0.entered, now: now()) <= days }.sorted { (s[$0.id] ?? 0, $0.id) > (s[$1.id] ?? 0, $1.id) }
    }

    /// Class I recalls first, newest on top, then papers by score. The list opens with the first two.
    /// Shared alerts, recalls among them, show in all three lists. An alert shows even when its journal is switched off.
    func alerts(_ audience: Audience) -> [Item] {
        let live = (feed?.items ?? [])
            .filter { $0.alert != nil && audience.includes($0) && library.action($0.id) != .skip && !library.dismissed.contains($0.id) && Day.age($0.entered, now: now()) <= ($0.isRecall ? 60 : 14) }
        let s = scores()
        let recalls = live.filter(\.isRecall).sorted { ($0.entered, $0.id) > ($1.entered, $1.id) }
        let papers = live.filter { !$0.isRecall }.sorted { (s[$0.id] ?? 0, $0.id) > (s[$1.id] ?? 0, $1.id) }
        return recalls + papers
    }
    func today(_ audience: Audience) -> [Item] {
        // A dismissed paper alert does not come back as a numbered paper; its topic list still has it.
        let shown = Set(alerts(audience).map(\.id)).union(library.dismissed)
        return Ranking.today(for: audience, papers.filter { !shown.contains($0.id) }, score: scores(), groups: feed?.groups ?? [:], now: now())
    }
    /// Twelve papers. In the Specialty lists, at most seven are shared, so that side's own papers keep room.
    func week(_ audience: Audience) -> [Item] {
        var room = audience == .both ? Int.max : 7
        return Array(ranked(papers(audience), days: 7).filter { item in
            guard item.audience == Audience.both.rawValue else { return true }
            room -= 1
            return room >= 0
        }.prefix(12))
    }
    func topic(_ topic: String, _ audience: Audience) -> [Item] { Array(ranked(papers(audience).filter { $0.topic == topic }, days: 14).prefix(20)) }
    func topics(_ audience: Audience) -> [String] {
        let present = Set(ranked(papers(audience), days: 14).map(\.topic))
        return Topics.all.filter(present.contains)
    }
    func journal(_ shelf: String?) -> [Item] {
        papers.filter { shelf == nil ? $0.shelf != Self.otherJournals : $0.shelf == shelf }.filter { Day.age($0.entered, now: now()) <= 30 }
            .sorted { ($0.entered, $0.score) > ($1.entered, $1.score) }
    }
    static let otherJournals = "Other"
    var journals: [Journal] { feed?.journals ?? [] }
    var journalsOn: [Journal] { journals.filter { !library.journalsOff.contains($0.id) } }
    var recalls: [Item] { (feed?.items ?? []).filter { $0.isRecall && library.action($0.id) != .skip }.sorted { $0.entered > $1.entered } }
    var saved: [Item] { library.saved }

    func item(_ id: String) -> Item? { feed?.items.first { $0.id == id } ?? library.entries[id]?.item }

    // MARK: Meetings

    struct Due: Identifiable {
        var meeting: Meeting
        var deadline: Meeting.Deadline
        var id: String { "\(meeting.id) \(deadline.label)" }
    }
    /// A deadline this many days away or fewer is shown in red and on the front page.
    static let soon = 14

    func daysLeft(_ day: String) -> Int { Day.left(day, now: now()) }
    /// The site's list, or the one this version came with while the site sends none.
    private var allMeetings: [Meeting] { feed?.meetings ?? Self.bundledMeetings }
    private static let bundledMeetings: [Meeting] = Bundle.main.url(forResource: "meetings", withExtension: "json")
        .flatMap { try? JSONDecoder().decode([Meeting].self, from: Data(contentsOf: $0)) } ?? []
    var meetings: [Meeting] { allMeetings.filter { daysLeft($0.end) >= 0 }.sorted { ($0.start, $0.id) < ($1.start, $1.id) } }
    func meeting(_ id: String) -> Meeting? { allMeetings.first { $0.id == id } }
    func isOver(_ meeting: Meeting) -> Bool { daysLeft(meeting.end) < 0 }
    /// Meetings under way that have late-breaking research to show.
    var underWay: [Meeting] { meetings.filter { daysLeft($0.start) <= 0 && !$0.lateBreaking.isEmpty } }
    /// Past meetings whose late-breaking research is still listed, newest first.
    var past: [Meeting] { allMeetings.filter { isOver($0) && !$0.lateBreaking.isEmpty }.sorted { $0.end > $1.end } }
    func overlaps(_ meeting: Meeting) -> [Meeting] { meetings.filter(meeting.overlaps) }
    func deadlines(_ meeting: Meeting) -> [Meeting.Deadline] { meeting.deadlines.filter { daysLeft($0.date) >= 0 }.sorted { $0.date < $1.date } }
    /// Coming deadlines of the meetings followed, soonest first.
    var due: [Due] {
        meetings.filter { library.meetings.contains($0.id) }
            .flatMap { meeting in deadlines(meeting).filter { library.deadlineKinds.contains($0.kind) }.map { Due(meeting: meeting, deadline: $0) } }
            .sorted { ($0.deadline.date, $0.id) < ($1.deadline.date, $1.id) }
    }
    func toggleMeeting(_ id: String) {
        library.meetings.formSymmetricDifference([id])
        syncReminders(ask: library.meetings.contains(id))
    }
    func setDeadlineKind(_ kind: String, on: Bool) {
        if on { library.deadlineKinds.insert(kind) } else { library.deadlineKinds.remove(kind) }
        syncReminders()
    }
    /// One change at a time, so an older plan never lands after a newer one.
    private func syncReminders(ask: Bool = false) {
        let before = reminderWork
        reminderWork = Task {
            await before?.value
            if ask { remindersBlocked = !(await Reminder.allowed()) }
            await MeetingReminders.sync(MeetingReminders.plan(meetings, following: library.meetings, kinds: library.deadlineKinds, now: now()))
        }
    }
    func openMeeting(_ id: String) {
        tab = .meetings
        requested = id
    }

    // MARK: Actions

    func set(_ action: Action?, for item: Item) {
        library.entries[item.id] = action.map { Library.Entry(item: item, action: $0, at: now()) }
        switch action {
        case .save: toast = Toast(text: "Saved")
        case .skip: toast = Toast(text: "Skipped. Similar papers will rank lower.", undo: item.id)
        case nil: toast = nil
        }
    }
    func dismissAlert(_ item: Item) {
        library.dismissed.insert(item.id)
        toast = Toast(text: item.isRecall ? "Dismissed. It stays under FDA recalls." : "Alert dismissed", undo: item.id)
    }
    func restoreAlert(_ id: String) { library.dismissed.remove(id) }
    /// Takes back the skip or the dismissal the toast is about.
    func undo(_ id: String) {
        if library.action(id) == .skip { library.entries[id] = nil } else { restoreAlert(id) }
        toast = nil
    }
    func removeSaved(_ id: String) {
        var next = library
        next.entries[id] = nil
        next.notes[id] = nil
        library = next
    }
    func note(_ id: String) -> String { library.notes[id] ?? "" }
    func setNote(_ text: String, for id: String) {
        library.notes[id] = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }
    func isRead(_ id: String) -> Bool { library.read.contains(id) }
    func setRead(_ read: Bool, _ id: String) { if read { library.read.insert(id) } else { library.read.remove(id) } }
    func show(_ side: Audience) { library.side = side }
    func toggleTopic(_ topic: String) { library.topics.formSymmetricDifference([topic]) }
    func setJournals(_ ids: [String], on: Bool) { if on { library.journalsOff.subtract(ids) } else { library.journalsOff.formUnion(ids) } }
    func clearSkipped() { library.entries = library.entries.filter { $0.value.action != .skip } }

    func open(_ url: URL) {
        guard url.scheme == "dailybrief" else { return }
        switch url.host() {
        case "paper": tab = .team; requested = url.lastPathComponent
        case let host?:
            if let side = Audience(rawValue: host), side != .both { tab = .specialty; show(side) } else { tab = Tab(rawValue: host) ?? .team }
        case nil: break
        }
    }

    func openFridayReview() {
        tab = .team
        picks[.both] = .week
    }

    /// A tapped recall notification. The background check may have found a list newer than the one on screen.
    func openRecall(_ id: String) {
        if item(id) == nil, demo == nil, let newer = client.cached() { feed = newer }
        tab = .team
        requested = id
    }

    private func store() {
        do { try file.save(library) } catch { toast = Toast(text: "Could not save. Check the free space on this device.") }
    }
}
