import Foundation

struct Item: Codable, Identifiable, Hashable {
    var id: String
    var kind: String
    var title: String
    var authors: [String]
    var journal: String
    var shelf: String?
    var published: String?
    var entered: String
    /// "both", "surgery" or "cardiology". Papers saved with the surgery-only version have none.
    var audience: String?
    var topic: String
    var design: String
    var sample: String?
    var why: String?
    var summary: String?
    var limits: String?
    var forSurgeon: String?
    var forCardiologist: String?
    var alert: String?
    var notice: String?
    var url: String
    var doi: String?
    /// The site's score before anything personal is applied.
    var score: Double

    var isRecall: Bool { kind == "recall" }

    /// The paper at its journal, or the FDA notice.
    var fullTextURL: URL? { doi.flatMap { Self.web("https://doi.org/\($0)") } ?? sourceURL }
    var sourceURL: URL? { Self.web(url) }

    /// Names AI as the source when AI, not a fixed rule or the FDA, raised the alert.
    var alertLine: String { alert.map { "\($0 == "Could change practice" ? "AI alert" : "Alert") · \($0)" } ?? "" }

    var designLabel: String? { design == "Other" ? nil : design }

    var sourceLine: String {
        var line = authors.isEmpty ? "" : authors.joined(separator: ", ").trimmingCharacters(in: ["."]) + ". "
        line += journal
        if let published, let day = Day.label(published) { line += ", \(day)" }
        return line
    }

    private static func web(_ text: String) -> URL? {
        guard let url = URL(string: text), url.scheme == "https" else { return nil }
        return url
    }
}

struct Feed: Codable {
    var version: Int
    var updated: String?
    var journals: [Journal]
    var items: [Item]
    /// Missing from a copy cached before the meetings list existed.
    var meetings: [Meeting]?

    var updatedDate: Date? { updated.flatMap(Day.timestamp) }
    /// Which side each journal belongs to, by the short name that papers carry.
    var groups: [String: String] { Dictionary(journals.map { ($0.id, $0.group) }, uniquingKeysWith: { a, _ in a }) }
}

/// A journal the brief draws from. The list comes with the feed, so one can be added without a new app.
struct Journal: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var group: String
}

/// A society meeting. The list comes with the feed, so a date can change without a new app.
struct Meeting: Codable, Identifiable, Hashable {
    struct Deadline: Codable, Hashable {
        var label: String
        var date: String
        var kind: String
    }
    static let registration = "registration", submission = "submission"

    var id: String
    var name: String
    var full: String
    var start: String
    var end: String
    var city: String
    /// "both", "surgery" or "cardiology".
    var side: String
    var url: String
    /// The day someone last compared this with the official page.
    var checked: String
    var note: String?
    var deadlines: [Deadline]
    /// The society's page or program that lists the late-breaking research.
    var program: String?
    var studies: [Study]?

    var link: URL? { Study.web(url) }
    var programLink: URL? { program.flatMap(Study.web) }
    var lateBreaking: [Study] { studies ?? [] }
    /// "Jan 28 to 31", or "Sep 30 to Oct 2".
    var dates: String { "\(Day.short(start)) to \(start.prefix(7) == end.prefix(7) ? Day.part(end, "d") : Day.short(end))" }
    func overlaps(_ other: Meeting) -> Bool { id != other.id && start <= other.end && end >= other.start }
    static func overlapLine(_ others: [Meeting]) -> String { "Overlaps " + others.map(\.name).joined(separator: ", ") }
}

/// One late-breaking study of a meeting, and its paper once a journal has published it.
struct Study: Codable, Identifiable, Hashable {
    var id: String
    /// The trial's name, when it has one.
    var trial: String?
    var title: String
    /// The day at the meeting, and the moment its session starts.
    var day: String
    var at: String
    var doi: String?
    var journal: String?
    var out: String?
    /// The paper in the brief, once it has a summary.
    var item: String?

    var link: URL? { doi.flatMap { Self.web("https://doi.org/\($0)") } }
    /// The site already holds a paper back until its session starts.
    var isOut: Bool { link != nil }
    static func web(_ text: String) -> URL? { URL(string: text).flatMap { $0.scheme == "https" ? $0 : nil } }
}

enum Audience: String, Codable {
    case both, surgery, cardiology
    /// The Heart Team list holds shared papers. The two Specialty lists hold that side's own papers and the shared ones.
    func includes(_ item: Item) -> Bool { item.audience == rawValue || item.audience == Audience.both.rawValue }
}

enum Topics {
    static let choices = ["Aortic valve", "Mitral and tricuspid", "Coronary", "Aorta", "LVAD and shock", "Heart failure and transplant", "Atrial fibrillation",
                          "EP and devices", "Endocarditis", "Prevention", "Pulmonary embolism", "Pulmonary hypertension", "Imaging", "Perioperative and ICU"]
    /// "Other" is a leftover group, so it is not offered as an interest.
    static let all = choices + ["Other"]
    private static let short = ["Heart failure and transplant": "Heart failure", "Perioperative and ICU": "ICU",
                                // Names from the surgery-only version, still on papers saved with it.
                                "Valve surgery": "Valve", "Transcatheter valve": "Structural", "MCS and ECMO": "MCS", "Arrhythmia surgery": "Arrhythmia", "Quality and outcomes": "Quality"]
    static func label(_ topic: String) -> String { short[topic] ?? topic }

    /// Topics picked in the surgery-only version, under their new names.
    static func updated(_ topic: String) -> [String] {
        switch topic {
        case "Valve surgery", "Transcatheter valve": ["Aortic valve", "Mitral and tricuspid"]
        case "Aortic": ["Aorta"]
        case "MCS and ECMO": ["LVAD and shock"]
        case "Arrhythmia surgery": ["Atrial fibrillation"]
        default: choices.contains(topic) ? [topic] : []
        }
    }
}

enum Day {
    static let seconds = 86_400.0

    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func date(_ day: String) -> Date? { parser.date(from: day) }

    static func age(_ day: String, now: Date) -> Int {
        guard let d = date(day) else { return .max / 1_000_000 }
        return max(0, Int((now.timeIntervalSince(d) / seconds).rounded(.down)))
    }

    /// The start of that calendar day where the reader is. Deadlines and meetings are days, not moments.
    static func local(_ day: String, _ calendar: Calendar = .current) -> Date? {
        let n = day.split(separator: "-").compactMap { Int($0) }
        return n.count == 3 ? calendar.date(from: DateComponents(year: n[0], month: n[1], day: n[2])) : nil
    }
    /// Days from today to that day: 0 is today, below 0 is past.
    static func left(_ day: String, now: Date, _ calendar: Calendar = .current) -> Int {
        guard let d = local(day, calendar) else { return -1 }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: d).day ?? -1
    }
    /// "Jan 8".
    static func short(_ day: String) -> String { "\(part(day, "MMM")) \(part(day, "d"))" }
    static func part(_ day: String, _ format: String) -> String {
        guard let d = date(day) else { return "" }
        let f = DateFormatter()
        f.locale = parser.locale
        f.timeZone = parser.timeZone
        f.dateFormat = format
        return f.string(from: d)
    }

    static func label(_ day: String) -> String? { text(day, .init(locale: Locale(identifier: "en_US")).month(.abbreviated).day().year()) }
    static func month(_ day: String) -> String? { text(day, .init(locale: Locale(identifier: "en_US")).month(.abbreviated).year()) }

    private static func text(_ day: String, _ style: Date.FormatStyle) -> String? {
        guard let d = date(day) else { return nil }
        var style = style
        style.timeZone = TimeZone(identifier: "UTC")!
        return d.formatted(style)
    }

    /// The database writes microseconds, which the system parser rejects.
    static func timestamp(_ text: String) -> Date? {
        ISO8601DateFormatter().date(from: text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression))
    }
}
