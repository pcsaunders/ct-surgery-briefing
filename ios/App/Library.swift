import Foundation

/// Everything personal: saves, skips, notes, read marks, chosen topics and journals. It stays on the device.
struct Library: Codable, Equatable {
    struct Entry: Codable, Equatable {
        /// A full copy, so a saved paper stays readable after it leaves the feed.
        var item: Item
        var action: Action
        var at: Date
    }
    var entries: [String: Entry] = [:]
    var notes: [String: String] = [:]
    var read: Set<String> = []
    var topics: Set<String> = []
    /// Journals switched off, so one added to the brief later starts switched on.
    var journalsOff: Set<String> = []
    /// Meetings followed, and which of their deadlines to be reminded of.
    var meetings: Set<String> = []
    var deadlineKinds: Set<String> = [Meeting.registration, Meeting.submission]
    /// Alerts taken off the top of the lists. A dismissed recall stays under FDA recalls.
    var dismissed: Set<String> = []
    /// The side last shown under Specialty: surgery or cardiology.
    var side = Audience.surgery

    init() {}

    init(from decoder: Decoder) throws { // fields added later must not break an older file
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entries = try c.decodeIfPresent([String: Entry].self, forKey: .entries) ?? [:]
        notes = try c.decodeIfPresent([String: String].self, forKey: .notes) ?? [:]
        read = try c.decodeIfPresent(Set<String>.self, forKey: .read) ?? []
        topics = Set((try c.decodeIfPresent(Set<String>.self, forKey: .topics) ?? []).flatMap(Topics.updated))
        journalsOff = try c.decodeIfPresent(Set<String>.self, forKey: .journalsOff) ?? []
        meetings = try c.decodeIfPresent(Set<String>.self, forKey: .meetings) ?? []
        deadlineKinds = try c.decodeIfPresent(Set<String>.self, forKey: .deadlineKinds) ?? [Meeting.registration, Meeting.submission]
        dismissed = try c.decodeIfPresent(Set<String>.self, forKey: .dismissed) ?? []
        side = (try? c.decodeIfPresent(Audience.self, forKey: .side)) ?? .surgery
    }

    var saved: [Item] { entries.values.filter { $0.action == .save }.sorted { $0.at > $1.at }.map(\.item) }
    var skippedCount: Int { entries.values.count { $0.action == .skip } }
    var weights: [String: Double] { Ranking.learn(entries.values.map { ($0.item, $0.action) }) }
    func action(_ id: String) -> Action? { entries[id]?.action }
}

struct LibraryFile {
    var url = URL.applicationSupportDirectory.appending(path: "library.json")

    func load() -> Library {
        guard let data = try? Data(contentsOf: url) else { return Library() }
        if let library = try? JSONDecoder().decode(Library.self, from: data) { return library }
        // Never write over a file that could not be read: set it aside so it can be recovered.
        try? FileManager.default.moveItem(at: url, to: url.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json"))
        return Library()
    }

    func save(_ library: Library) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(library).write(to: url, options: .atomic)
    }
}
