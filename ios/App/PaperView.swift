import SwiftUI

struct PaperView: View {
    let item: Item
    @Environment(BriefModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var width
    @State private var note = ""
    @State private var confirming = false
    @FocusState private var writing: Bool

    var body: some View {
        let saved = model.library.action(item.id) == .save
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if item.alert != nil {
                    Text(item.alertLine).font(.heading(13, .caption)).tracking(0.7).textCase(.uppercase).foregroundStyle(Ink.red)
                        .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Ink.redBack).overlay(alignment: .top) { Rectangle().fill(Ink.red).frame(height: 3) }
                        .padding(.bottom, 16)
                }
                MetaLine(item: item)
                Text(item.title).font(.strong(24, .title2)).tracking(-0.3).foregroundStyle(Ink.ink).padding(.top, 6).accessibilityAddTraits(.isHeader)
                Text(item.sourceLine).font(.text(15)).foregroundStyle(Ink.soft).padding(.top, 8)

                Flow(spacing: 8) {
                    Button(saved ? "Saved" : "Save") {
                        if !saved { model.set(.save, for: item) } else if model.note(item.id).isEmpty { model.removeSaved(item.id) } else { confirming = true }
                    }
                    .buttonStyle(SquareButton(filled: true)).accessibilityIdentifier("save").accessibilityHint(saved ? "Removes it from Saved" : "")
                    if !saved {
                        Button("Skip") {
                            model.set(.skip, for: item)
                            if width != .regular { dismiss() }
                        }
                        .buttonStyle(SquareButton())
                    }
                    if let url = item.fullTextURL { Link(item.isRecall ? "FDA notice" : "Full paper", destination: url).buttonStyle(SquareButton()) }
                    if !item.isRecall, item.doi != nil, let url = item.sourceURL { Link("PubMed", destination: url).buttonStyle(SquareButton()) }
                    if item.fullTextURL != nil {
                        ShareLink(item: Self.shareText(item, store: AppInfo.link("StoreURL")), subject: Text(item.title)) { Text("Send to a colleague") }
                            .buttonStyle(SquareButton()).accessibilityIdentifier("send")
                    }
                }
                .padding(.vertical, 18)

                if let why = item.why { Section("Why it matters", why, strong: true) }
                if let summary = item.summary { Section("Summary", summary) }
                if let limits = item.limits { Section("Limitation", limits) }
                if let notice = item.notice {
                    Section("FDA wording", notice)
                    Text("This may be an excerpt. The FDA notice has every device, model and lot number.").font(.text(13, .caption)).foregroundStyle(Ink.muted).padding(.top, 14)
                }
                if !item.isRecall {
                    Text(item.summary == nil ? "No summary for this paper yet. The abstract is on PubMed." : "Written by AI from the abstract only, not the full paper. Check the source before acting on it.")
                        .font(.text(13, .caption)).foregroundStyle(Ink.muted).padding(.top, 14)
                }
                if item.summary != nil, let url = AppInfo.link("SupportURL") {
                    Link("Report a mistake", destination: url).buttonStyle(SquareButton()).padding(.top, 14)
                }
                if saved { notes }
            }
            .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 40)
            .frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Ink.paper)
        .confirmationDialog("Remove this paper from Saved? Your note is deleted too.", isPresented: $confirming, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { note = ""; model.removeSaved(item.id) }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { writing = false } }
        }
        .onAppear { note = model.note(item.id) }
    }

    /// One piece of text, because many apps drop the message when a link is shared beside it.
    static func shareText(_ item: Item, store: URL?) -> String {
        let journal = [item.journal, item.published.flatMap(Day.month)].compactMap { $0 }.joined(separator: ", ")
        var parts = ["\(item.title)\n\(journal)"]
        if !item.isRecall, let takeaway = item.why ?? item.summary {
            parts += [takeaway, "AI summary of the abstract." + (item.limits.map { " Main limit: \($0)" } ?? "")]
        }
        if let url = item.fullTextURL { parts.append(url.absoluteString) }
        parts.append("Sent from \(AppInfo.name)" + (store.map { "\n\($0.absoluteString)" } ?? ""))
        return parts.joined(separator: "\n\n")
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Ink.ink).frame(height: 3)
            Text("Your note").font(.heading(18, .title3)).tracking(-0.4).textCase(.uppercase).foregroundStyle(Ink.ink)
            TextField("Add a note", text: $note, axis: .vertical).lineLimit(4...).font(.text(16)).foregroundStyle(Ink.ink)
                .focused($writing).padding(12).overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: 1.5)).accessibilityIdentifier("note")
                .onChange(of: note) { model.setNote(note, for: item.id) }
            Text("Notes stay on this device. Do not include patient information.").font(.text(13, .caption)).foregroundStyle(Ink.muted)
        }
        .padding(.top, 28)
    }

    private struct Section: View {
        let title: String, text: String, strong: Bool
        init(_ title: String, _ text: String, strong: Bool = false) { self.title = title; self.text = text; self.strong = strong }
        var body: some View {
            VStack(alignment: .leading, spacing: 5) {
                Rectangle().fill(Ink.line).frame(height: 1).padding(.bottom, 9)
                Text(title).font(.label(12)).tracking(0.8).textCase(.uppercase).foregroundStyle(Ink.muted).accessibilityAddTraits(.isHeader)
                Text(text).font(strong ? .semi(17) : .text(17)).foregroundStyle(Ink.ink).lineSpacing(3).textSelection(.enabled)
            }
            .padding(.bottom, 16)
        }
    }
}
