import SwiftUI

struct TodayView: View {
    @Environment(BriefModel.self) private var model
    @State private var allAlerts = false
    private static let alertsShown = 2

    var body: some View {
        let alerts = model.alerts, today = model.today
        Shell(tab: .today, first: today.first?.id) { picked in
            PaperList {
                if model.feed == nil {
                    LoadingRow()
                } else {
                    if !alerts.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(allAlerts ? alerts : Array(alerts.prefix(Self.alertsShown))) { item in AlertRow(item: item) { picked.wrappedValue = item.id } }
                            if alerts.count > Self.alertsShown {
                                Button(allAlerts ? "Show fewer alerts" : "All \(alerts.count) alerts") { allAlerts.toggle() }
                                    .buttonStyle(SquareButton()).accessibilityIdentifier("all-alerts")
                            }
                        }
                        .plainRow().padding(.top, 14)
                    }
                    Heading("Today", today.isEmpty ? nil : "The \(today.count) top-ranked new papers")
                    if today.isEmpty { Empty("No new paper ranked high enough today. The Week tab has the best of the last seven days.") }
                    ForEach(Array(today.enumerated()), id: \.element.id) { i, item in PaperRow(item: item, rank: i + 1, picked: picked) }
                }
            }
        }
    }
}

struct WeekView: View {
    @Environment(BriefModel.self) private var model

    var body: some View {
        let week = model.week, unread = model.saved.filter { !model.isRead($0.id) }
        Shell(tab: .week, first: week.first?.id) { picked in
            PaperList {
                Heading("Friday review", "The best of the last seven days")
                if week.isEmpty { Empty("Nothing ranked in the last seven days.") }
                ForEach(Array(week.enumerated()), id: \.element.id) { i, item in PaperRow(item: item, rank: i + 1, picked: picked) }
                if !unread.isEmpty {
                    Heading("Saved, not read", nil)
                    ForEach(unread) { PaperRow(item: $0, picked: picked) }
                }
            }
        }
    }
}

struct TopicsView: View {
    @Environment(BriefModel.self) private var model
    @State private var topic = "" // empty means all topics
    private static let recalls = "FDA recalls"

    var body: some View {
        let groups = Topics.all.map { ($0, model.topic($0)) }.filter { !$0.1.isEmpty }
        let recalls = model.recalls
        Shell(tab: .topics, first: groups.first { topic.isEmpty || $0.0 == topic }?.1.first?.id) { picked in
            PaperList {
                Heading("Topics", "Top-ranked papers of the last 14 days")
                Chips(options: ["", ] + groups.map(\.0) + (recalls.isEmpty ? [] : [Self.recalls]), on: { $0 == topic }, label: { $0.isEmpty ? "All" : Topics.label($0) }) { topic = $0 }
                    .plainRow().padding(.bottom, 10)
                if topic == Self.recalls {
                    Text("Class I and Class II recalls of cardiac surgery devices, posted in the last 60 days").font(.text(15)).foregroundStyle(Ink.muted).plainRow().padding(.bottom, 8)
                    ForEach(recalls) { PaperRow(item: $0, picked: picked) }
                } else {
                    ForEach(groups.filter { topic.isEmpty || $0.0 == topic }, id: \.0) { name, items in
                        if topic.isEmpty { SubHeading(Topics.label(name)) }
                        ForEach(topic.isEmpty ? Array(items.prefix(3)) : items) { PaperRow(item: $0, picked: picked) }
                    }
                    if groups.isEmpty { Empty("No papers in the last 14 days.") }
                }
            }
        }
    }
}

struct JournalsView: View {
    @Environment(BriefModel.self) private var model
    @State private var shelf = "All"

    var body: some View {
        let items = model.journal(shelf == "All" ? nil : shelf)
        Shell(tab: .journals, first: items.first?.id) { picked in
            PaperList {
                Heading("Journals", "New papers from the last 30 days, without thoracic or congenital")
                Chips(options: ["All", "Annals", "JTCVS", "JTCVS Open", "EJCTS"], on: { $0 == shelf }, label: { $0 }) { shelf = $0 }
                    .plainRow().padding(.bottom, 10)
                if items.isEmpty { Empty(shelf == "All" ? "Nothing new in the last 30 days." : "PubMed has not listed any new \(shelf) papers in the last 30 days.") }
                ForEach(items) { PaperRow(item: $0, picked: picked) }
            }
        }
    }
}

struct SavedView: View {
    @Environment(BriefModel.self) private var model
    @State private var unreadOnly = false

    var body: some View {
        let items = model.saved.filter { !unreadOnly || !model.isRead($0.id) }
        Shell(tab: .saved, first: items.first?.id) { picked in
            PaperList {
                Heading("Saved", "Kept on this device, with your notes")
                if !model.saved.isEmpty {
                    Chips(options: [false, true], on: { $0 == unreadOnly }, label: { $0 ? "Not read" : "All" }) { unreadOnly = $0 }
                        .plainRow().padding(.bottom, 10)
                }
                if items.isEmpty { Empty(unreadOnly && !model.saved.isEmpty ? "You have read everything you saved." : "Tap Save on a paper and it appears here. Saved papers stay readable offline.") }
                ForEach(items) { PaperRow(item: $0, picked: picked, note: model.note($0.id)) }
            }
        }
    }
}

// MARK: Pieces

struct PaperList<Content: View>: View {
    @Environment(BriefModel.self) private var model
    @ViewBuilder let content: Content

    var body: some View {
        List { content }
            .listStyle(.plain).scrollContentBackground(.hidden).background(Ink.paper)
            .environment(\.defaultMinListRowHeight, 1)
            .contentMargins(.bottom, 24, for: .scrollContent)
            .refreshable { await model.refresh(force: true) }
    }
}

extension View {
    func plainRow() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)).listRowSeparator(.hidden).listRowBackground(Ink.paper)
    }
}

struct Heading: View {
    let title: String, lead: String?
    init(_ title: String, _ lead: String?) { self.title = title; self.lead = lead }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.heading(30)).tracking(-0.9).textCase(.uppercase).foregroundStyle(Ink.ink).accessibilityAddTraits(.isHeader)
            if let lead { Text(lead).font(.text(15)).foregroundStyle(Ink.muted) }
        }
        .padding(.top, 20).padding(.bottom, 10).plainRow()
    }
}

struct SubHeading: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Ink.ink).frame(height: 3)
            Text(title).font(.heading(20, .title3)).tracking(-0.5).textCase(.uppercase).foregroundStyle(Ink.ink).accessibilityAddTraits(.isHeader)
        }
        .padding(.top, 16).padding(.bottom, 6).plainRow()
    }
}

struct Empty: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.text(16)).foregroundStyle(Ink.muted).padding(.vertical, 16).plainRow() }
}

struct LoadingRow: View {
    @Environment(BriefModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.loading || model.problem == nil {
                ProgressView("Loading the brief").font(.text(16)).frame(maxWidth: .infinity)
            } else {
                Text("\(model.problem ?? "Could not load the brief"). Once the brief has loaded, you can read it offline.").font(.text(16)).foregroundStyle(Ink.soft)
                Button("Try again") { Task { await model.refresh(force: true) } }.buttonStyle(SquareButton(filled: true))
            }
        }
        .padding(.vertical, 32).plainRow()
    }
}

struct AlertRow: View {
    let item: Item
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: 0) {
                Rectangle().fill(Ink.red).frame(width: 4)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.alertLine).font(.label(11.5)).tracking(0.6).textCase(.uppercase).foregroundStyle(Ink.red).lineLimit(1)
                    Text(item.title).font(.semi(15)).foregroundStyle(Ink.ink).lineLimit(item.isRecall ? 3 : 2).multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true) // or the list squeezes long titles to one line
            .background(Ink.redBack).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine)
    }
}

struct MetaLine: View {
    let item: Item
    var body: some View {
        let rest = [item.isRecall ? "Recall" : item.designLabel, item.sample].compactMap { $0 }.map { " · \($0)" }.joined()
        (Text(Topics.label(item.topic)).foregroundStyle(Ink.topic) + Text(rest).foregroundStyle(Ink.muted))
            .font(.label(12)).tracking(0.8).textCase(.uppercase)
    }
}

struct PaperRow: View {
    let item: Item
    var rank: Int?
    @Binding var picked: String?
    var note = ""
    @Environment(BriefModel.self) private var model
    @Environment(\.shownPaper) private var shownPaper

    init(item: Item, rank: Int? = nil, picked: Binding<String?>, note: String = "") {
        self.item = item; self.rank = rank; _picked = picked; self.note = note
    }

    var body: some View {
        let read = model.isRead(item.id), saved = model.library.action(item.id) == .save
        Button { picked = item.id } label: {
            VStack(alignment: .leading, spacing: 0) {
                Rectangle().fill(Ink.line).frame(height: 1)
                HStack(alignment: .top, spacing: 0) {
                    if let rank {
                        Text("\(rank)").font(.heading(30)).tracking(-1.2).foregroundStyle(Ink.red).frame(width: 44, alignment: .leading).offset(y: -4)
                            .accessibilityLabel("Number \(rank)")
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        MetaLine(item: item).lineLimit(1)
                        Text(item.title).font(.strong(18)).foregroundStyle(read ? Ink.muted : Ink.ink).lineSpacing(1)
                        if let why = item.why {
                            (Text("AI: ").font(.semi(15)).foregroundStyle(Ink.muted) + Text(why)).font(.text(15)).foregroundStyle(Ink.soft).lineLimit(3)
                        } else if let notice = item.notice {
                            Text(notice).font(.text(15)).foregroundStyle(Ink.soft).lineLimit(3)
                        }
                        if !note.isEmpty { Text("Note: \(note)").font(.semi(14)).foregroundStyle(Ink.ink).lineLimit(2) }
                        HStack(spacing: 10) {
                            Text(item.journal).lineLimit(1)
                            if saved { mark("Saved", "bookmark.fill") }
                            if read { mark("Read", "checkmark") }
                        }
                        .font(.text(13, .caption)).foregroundStyle(Ink.muted)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 15)
            }
            .background { if shownPaper == item.id { Ink.line.opacity(0.35).padding(.horizontal, -16) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).plainRow()
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("paper")
        .swipeActions(edge: .leading) {
            if !saved { Button("Save", systemImage: "bookmark") { model.set(.save, for: item) }.tint(Ink.topic) }
        }
        .swipeActions(edge: .trailing) {
            if !saved { Button("Skip", systemImage: "xmark") { model.set(.skip, for: item) }.tint(Ink.red) }
            Button(read ? "Not read" : "Read", systemImage: read ? "circle" : "checkmark") { model.setRead(!read, item.id) }.tint(Ink.muted)
        }
    }
}

private func mark(_ text: String, _ symbol: String) -> some View {
    HStack(spacing: 4) { Image(systemName: symbol).imageScale(.small); Text(text) }
}

struct SquareButton: ButtonStyle {
    var filled = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.strong(15, .subheadline)).lineLimit(1)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .foregroundStyle(filled ? Ink.paper : Ink.ink)
            .background(filled ? Ink.ink : Ink.paper)
            .overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: 1.5))
            .contentShape(Rectangle()).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct Chips<Option: Hashable>: View {
    let options: [Option]
    let on: (Option) -> Bool
    let label: (Option) -> String
    let tap: (Option) -> Void
    var body: some View {
        Flow(spacing: 7) {
            ForEach(options, id: \.self) { option in
                let active = on(option)
                Button { tap(option) } label: {
                    Text(label(option)).font(.label(12.5)).tracking(0.5).textCase(.uppercase).lineLimit(1)
                        .padding(.horizontal, 11).frame(minHeight: 38)
                        .foregroundStyle(active ? Ink.paper : Ink.soft).background(active ? Ink.ink : Ink.paper)
                        .overlay(Rectangle().strokeBorder(active ? Ink.ink : Ink.line, lineWidth: 1.5)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

/// Lays chips out in rows that wrap.
struct Flow: Layout {
    var spacing: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity, spots = place(width, subviews)
        return CGSize(width: proposal.width ?? spots.map(\.maxX).max() ?? 0, height: spots.map(\.maxY).max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, spot) in zip(subviews, place(bounds.width, subviews)) {
            view.place(at: CGPoint(x: bounds.minX + spot.minX, y: bounds.minY + spot.minY), proposal: ProposedViewSize(spot.size))
        }
    }
    private func place(_ width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        return subviews.map { view in
            var size = view.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            defer { x += size.width + spacing; row = max(row, size.height) }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}
