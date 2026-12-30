import Foundation

/// The message sent to a colleague. It is one piece of text, because many apps drop the message when a link is shared beside it.
enum SharedText {
    static func text(_ item: Item, store: URL?) -> String {
        let takeaway = item.isRecall ? nil : item.summary.map { "\(short($0)) (AI summary)" }
        let journal = [item.journal, item.published.flatMap(Day.month)].compactMap { $0 }.joined(separator: ", ")
        let from = "via \(AppInfo.name)" + (store.map { "\n\($0.absoluteString)" } ?? "")
        let source = [journal, item.fullTextURL?.absoluteString].compactMap { $0 }.joined(separator: "\n")
        return [item.title, takeaway, source, from].compactMap { $0 }.joined(separator: "\n\n")
    }

    /// Drops statistics in parentheses. Returns the text unchanged if any parentheses hold something else, or a result that is
    /// not statistically significant where the words before it do not say so, because leaving that out would change the meaning.
    static func short(_ text: String) -> String {
        var out = "", end = text.startIndex
        for match in text.matches(of: #/ \(([^()]*)\)/#) {
            out += text[end..<match.range.lowerBound]
            end = match.range.upperBound
            let inside = String(match.1).replacing("–", with: "-").replacing("−", with: "-").replacing("CI, ", with: "CI ").replacing("; ", with: ", ")
            let clause = out.split(separator: #/[;,] | but | while | whereas | although /#).last ?? ""
            let saysNoDifference = clause.contains(#/\b(no|not|without|similar|comparable|nonsignificant|nonsignificantly|inconclusive)\b/#)
            guard inside.components(separatedBy: ", ").allSatisfy({ canDrop($0, saysNoDifference) }) else { return text }
        }
        return out + text[end...]
    }

    private static func canDrop(_ part: String, _ saysNoDifference: Bool) -> Bool {
        if let m = part.wholeMatch(of: #/95% CI ([-+]?[0-9]*\.?[0-9]+)%?(?:-| to )([-+]?[0-9]*\.?[0-9]+)%?/#) {
            guard let low = Double(m.1), let high = Double(m.2), low <= high else { return false }
            return saysNoDifference || !((low...high).contains(0) || (low...high).contains(1))
        }
        if let m = part.wholeMatch(of: #/[Pp] ?([<=>]) ?([0-9]*\.?[0-9]+)/#) { return saysNoDifference || (m.1 != ">" && (Double(m.2) ?? 1) < 0.05) }
        let number = #"[-+]?[0-9]*\.?[0-9]+%?( ?(mm ?Hg|mm|cm|min|minutes|hours|days|L/min|miles))?"#
        let effect = #"((adjusted|unadjusted|weighted|overlap-weighted) )?(HR|OR|RR|SHR|sHR|aHR|aOR|aRR|aSDHR|SMD|hazard ratio|odds ratio|risk ratio|mean difference) "#
        return part.range(of: "^(\(effect)\(number)|\(number) (vs|versus|v) \(number))$", options: .regularExpression) != nil
    }
}
