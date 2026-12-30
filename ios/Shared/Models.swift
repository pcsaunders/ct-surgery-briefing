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

enum Audience: String {
    case both, surgery, cardiology
    /// The shared tab holds shared papers. The other two hold that side's own papers and the shared ones.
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
