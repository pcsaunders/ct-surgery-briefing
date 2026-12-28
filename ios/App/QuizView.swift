import SwiftUI

/// An optional self-check at the end of a paper. Answers stay on the device.
struct QuizView: View {
    let item: Item
    let quiz: [Question]
    @Environment(BriefModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var started = false

    private var picks: [Int?] { quiz.map { model.answer($0, item.id) } }

    var body: some View {
        let picks = picks, answered = picks.compactMap { $0 }.count
        VStack(alignment: .leading, spacing: 14) {
            Rectangle().fill(Ink.ink).frame(height: 3)
            Text("Quick check").font(.heading(18, .title3)).tracking(-0.4).textCase(.uppercase).foregroundStyle(Ink.ink).accessibilityAddTraits(.isHeader)
            Text(quiz.count == 1 ? "One optional question, written by AI from the abstract." : "\(quiz.count) optional questions, written by AI from the abstract.")
                .font(.text(15)).foregroundStyle(Ink.soft)
            if started || answered > 0 {
                ForEach(Array(quiz.enumerated()), id: \.offset) { n, q in question(n, q, pick: picks[n]) }
                if answered == quiz.count {
                    Text("\(zip(quiz, picks).filter { $0.answer == $1 }.count) of \(quiz.count) right").font(.strong(18)).foregroundStyle(Ink.ink).accessibilityIdentifier("quiz-score")
                }
                Flow(spacing: 8) {
                    if answered > 0 { Button("Start over") { started = true; model.clearAnswers(item.id) }.buttonStyle(SquareButton()) }
                    Button("Report a question", action: report).buttonStyle(SquareButton())
                }
            } else {
                Button("I read it, quiz me") { started = true }.buttonStyle(SquareButton(filled: true)).accessibilityIdentifier("quiz-start")
            }
        }
    }

    private func question(_ n: Int, _ q: Question, pick: Int?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(n + 1). \(q.question)").font(.semi(17)).foregroundStyle(Ink.ink).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(q.options.enumerated()), id: \.offset) { i, option in
                let right = pick != nil && i == q.answer, wrong = pick == i && i != q.answer
                Button { model.setAnswer(i, to: q, item.id) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(option).font(right ? .semi(16) : .text(16)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if right { Image(systemName: "checkmark") } else if wrong { Image(systemName: "xmark") }
                    }
                    .foregroundStyle(right ? Ink.paper : wrong ? Ink.red : pick == nil ? Ink.ink : Ink.muted)
                    .padding(.horizontal, 14).padding(.vertical, 11).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(right ? Ink.ink : wrong ? Ink.redBack : Ink.paper)
                    .overlay(Rectangle().strokeBorder(right ? Ink.ink : wrong ? Ink.red : pick == nil ? Ink.ink : Ink.line, lineWidth: 1.5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).allowsHitTesting(pick == nil)
                .accessibilityLabel(right ? "\(option), right answer" : wrong ? "\(option), your answer, not right" : option)
                .accessibilityIdentifier("option-\(n)-\(i)")
            }
            if let pick {
                Text((pick == q.answer ? "Right. " : "Not quite. ") + q.explain).font(.text(15)).foregroundStyle(Ink.soft)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("quiz-result-\(n)")
            }
        }
        .padding(.bottom, 6)
    }

    /// Opens an email with the questions filled in, or the support page if there is no mail app.
    private func report() {
        var mail = URLComponents()
        mail.scheme = "mailto"
        mail.path = AppInfo.email
        mail.queryItems = [URLQueryItem(name: "subject", value: "Quiz question"),
                           URLQueryItem(name: "body", value: "What is wrong with it?\n\n\n\(item.title)\n\(item.url)\n\n" + quiz.map(\.question).joined(separator: "\n"))]
        guard let url = mail.url else { return }
        openURL(url) { opened in if !opened, let page = AppInfo.link("SupportURL") { openURL(page) } }
    }
}
