import SwiftUI

enum Tab: String { case today, week, topics, journals, saved }

@MainActor @Observable
final class BriefModel {
    struct Toast: Equatable { var text: String; var undo: String? }

    private(set) var feed: Feed?
    private(set) var library: Library { didSet { if library != oldValue { store() } } }
    private(set) var loading = false
    private(set) var problem: String?
    var toast: Toast?
    var tab = Tab.today
    /// A paper asked for from outside: a widget tap.
    var requested: String?

    @ObservationIgnored let now: () -> Date
    @ObservationIgnored private let client: FeedClient
    @ObservationIgnored private let file: LibraryFile
    @ObservationIgnored private let demo: Feed?
    @ObservationIgnored private var lastFetch: Date?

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

    private var papers: [Item] { (feed?.items ?? []).filter { !$0.isRecall && library.action($0.id) != .skip } }

    private func scores() -> [String: Double] {
        let weights = library.weights, topics = library.topics
        return Dictionary((feed?.items ?? []).map { ($0.id, Ranking.score($0, weights: weights, topics: topics)) }, uniquingKeysWith: { a, _ in a })
    }
    private func ranked(_ items: [Item], days: Int) -> [Item] {
        let s = scores()
        return items.filter { Day.age($0.entered, now: now()) <= days }.sorted { (s[$0.id] ?? 0, $0.id) > (s[$1.id] ?? 0, $1.id) }
    }

    /// Class I recalls first, newest on top, then papers by score. Today opens with the first two.
    var alerts: [Item] {
        let live = (feed?.items ?? [])
            .filter { $0.alert != nil && library.action($0.id) != .skip && Day.age($0.entered, now: now()) <= ($0.isRecall ? 60 : 14) }
        let s = scores()
        let recalls = live.filter(\.isRecall).sorted { ($0.entered, $0.id) > ($1.entered, $1.id) }
        let papers = live.filter { !$0.isRecall }.sorted { (s[$0.id] ?? 0, $0.id) > (s[$1.id] ?? 0, $1.id) }
        return recalls + papers
    }
    var today: [Item] {
        let shown = Set(alerts.map(\.id))
        return Ranking.today(papers.filter { !shown.contains($0.id) }, score: scores(), now: now())
    }
    var week: [Item] { Array(ranked(papers, days: 7).prefix(12)) }
    func topic(_ topic: String) -> [Item] { Array(ranked(papers.filter { $0.topic == topic }, days: 14).prefix(20)) }
    func journal(_ shelf: String?) -> [Item] {
        papers.filter { $0.shelf != nil && (shelf == nil || $0.shelf == shelf) && Day.age($0.entered, now: now()) <= 30 }
            .sorted { ($0.entered, $0.score) > ($1.entered, $1.score) }
    }
    var recalls: [Item] { (feed?.items ?? []).filter { $0.isRecall && library.action($0.id) != .skip }.sorted { $0.entered > $1.entered } }
    var saved: [Item] { library.saved }

    func item(_ id: String) -> Item? { feed?.items.first { $0.id == id } ?? library.entries[id]?.item }

    // MARK: Actions

    func set(_ action: Action?, for item: Item) {
        library.entries[item.id] = action.map { Library.Entry(item: item, action: $0, at: now()) }
        switch action {
        case .save: toast = Toast(text: "Saved")
        case .skip: toast = Toast(text: "Skipped. Similar papers will rank lower.", undo: item.id)
        case nil: toast = nil
        }
    }
    func undoSkip(_ id: String) {
        if library.action(id) == .skip { library.entries[id] = nil }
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
    func answer(_ q: Question, _ id: String) -> Int? { library.answers[id]?[q.question] }
    func setAnswer(_ option: Int, to q: Question, _ id: String) { library.answers[id, default: [:]][q.question] = option }
    func clearAnswers(_ id: String) { library.answers[id] = nil }
    func toggleTopic(_ topic: String) { library.topics.formSymmetricDifference([topic]) }
    func clearSkipped() { library.entries = library.entries.filter { $0.value.action != .skip } }

    func open(_ url: URL) {
        guard url.scheme == "dailybrief" else { return }
        switch url.host() {
        case "paper": tab = .today; requested = url.lastPathComponent
        case let host?: tab = Tab(rawValue: host) ?? .today
        case nil: break
        }
    }

    private func store() {
        do { try file.save(library) } catch { toast = Toast(text: "Could not save. Check the free space on this device.") }
    }
}
