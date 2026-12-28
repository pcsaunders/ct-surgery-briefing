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
    var topic: String
    var design: String
    var sample: String?
    var why: String?
    var summary: String?
    var limits: String?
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
    var items: [Item]

    var updatedDate: Date? { updated.flatMap(Day.timestamp) }
}

enum Topics {
    static let all = ["Coronary", "Valve surgery", "Transcatheter valve", "Aortic", "MCS and ECMO", "Heart failure and transplant",
                      "Arrhythmia surgery", "Perioperative and ICU", "Quality and outcomes", "Other"]
    /// "Other" is a leftover group, so it is not offered as an interest.
    static let choices = all.filter { $0 != "Other" }
    private static let short = ["Valve surgery": "Valve", "Transcatheter valve": "Structural", "MCS and ECMO": "MCS", "Heart failure and transplant": "Heart failure",
                                "Arrhythmia surgery": "Arrhythmia", "Perioperative and ICU": "ICU", "Quality and outcomes": "Quality"]
    static func label(_ topic: String) -> String { short[topic] ?? topic }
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
