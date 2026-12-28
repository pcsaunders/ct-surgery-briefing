import Foundation

/// The message sent to a colleague. It is one piece of text, because many apps drop the message when a link is shared beside it.
enum SharedText {
    static func text(_ item: Item, store: URL?) -> String {
        let takeaway = item.isRecall ? nil : item.summary.map { "\(short($0)) (AI summary)" }
        let journal = [item.journal, item.published.flatMap(Day.month)].compactMap { $0 }.joined(separator: ", ")
        let from = "via \(AppInfo.name)" + (store.map { "\n\($0.absoluteString)" } ?? "")
        return [takeaway ?? item.title, journal, item.fullTextURL?.absoluteString, from].compactMap { $0 }.joined(separator: "\n\n")
    }

    /// Drops statistics in parentheses. Returns the text unchanged if any parentheses hold something else, or a result that
    /// is not statistically significant, because leaving that out would change the meaning.
    static func short(_ text: String) -> String {
        for match in text.matches(of: #/ \(([^()]*)\)/#) {
            let inside = String(match.1).replacing("–", with: "-").replacing("−", with: "-").replacing("CI, ", with: "CI ").replacing("; ", with: ", ")
            guard inside.components(separatedBy: ", ").allSatisfy(canDrop) else { return text }
        }
        return text.replacing(#/ \([^()]*\)/#, with: "")
    }

    private static func canDrop(_ part: String) -> Bool {
        if let m = part.wholeMatch(of: #/95% CI ([-+]?[0-9]*\.?[0-9]+)%?(?:-| to )([-+]?[0-9]*\.?[0-9]+)%?/#) {
            guard let low = Double(m.1), let high = Double(m.2), low <= high else { return false }
            return !(low...high).contains(0) && !(low...high).contains(1)
        }
        if let m = part.wholeMatch(of: #/[Pp] ?([<=>]) ?([0-9]*\.?[0-9]+)/#) { return m.1 != ">" && (Double(m.2) ?? 1) < 0.05 }
        let number = #"[-+]?[0-9]*\.?[0-9]+%?( ?(mm ?Hg|mm|cm|min|minutes|hours|days|L/min|miles))?"#
        let effect = #"((adjusted|unadjusted|weighted|overlap-weighted) )?(HR|OR|RR|SHR|sHR|aHR|aOR|aRR|aSDHR|SMD|hazard ratio|odds ratio|risk ratio|mean difference) "#
        return part.range(of: "^(\(effect)\(number)|\(number) (vs|versus|v) \(number))$", options: .regularExpression) != nil
    }
}
