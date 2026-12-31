import SwiftUI

/// Heart Team, or one side under Specialty: today's list, the week, or one topic.
struct PapersView: View {
    let tab: Tab
    let audience: Audience
    @Environment(BriefModel.self) private var model
    @State private var allAlerts = false
    private static let alertsShown = 2

    var body: some View {
        let topics = model.topics(audience), recalls = model.recalls, pick = current(topics, recalls)
        let items = list(pick, recalls), alerts = pick == .today ? model.alerts(audience) : []
        Shell(tab: tab, first: items.first?.id) { picked in
            PaperList {
                if model.feed == nil {
                    LoadingRow()
                } else {
                    if tab == .specialty { SideSwitch() }
                    ScrollChips(options: options(topics, recalls), on: { $0 == pick }, label: Self.label) { model.picks[audience] = $0 }
                        .plainRow().padding(.top, 14)
                    if tab == .team, pick == .today {
                        ForEach(model.underWay) { meeting in StudiesNotice(meeting: meeting) { model.openMeeting(meeting.id) }.plainRow().padding(.top, 14) }
                    }
                    if tab == .team, pick == .today, let next = model.due.first, model.daysLeft(next.deadline.date) <= BriefModel.soon {
                        DeadlineNotice(due: next, left: model.daysLeft(next.deadline.date)) { model.openMeeting(next.meeting.id) }.plainRow().padding(.top, 14)
                    }
                    if !alerts.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(allAlerts ? alerts : Array(alerts.prefix(Self.alertsShown))) { item in AlertRow(item: item, dismiss: { withAnimation { model.dismissAlert(item) } }) { picked.wrappedValue = item.id } }
                            if alerts.count > Self.alertsShown {
                                Button(allAlerts ? "Show fewer alerts" : "All \(alerts.count) alerts") { allAlerts.toggle() }
                                    .buttonStyle(SquareButton()).accessibilityIdentifier("all-alerts")
                            }
                        }
                        .plainRow().padding(.top, 14)
                    }
                    Heading(title(pick), lead(pick, items.count))
                    if items.isEmpty { Empty(pick == .today ? "No new paper ranked high enough today. This week has the best of the last seven days." : "Nothing here from the journals you have on.") }
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, item in PaperRow(item: item, rank: pick == .recalls ? nil : i + 1, picked: picked, side: audience) }
                }
            }
        }
    }

    private func options(_ topics: [String], _ recalls: [Item]) -> [Pick] {
        var all: [Pick] = [.today, .week]
        all += topics.map { Pick.topic($0) }
        if !recalls.isEmpty { all.append(.recalls) }
        return all
    }
    /// A topic can empty out while it is picked, for example when a journal is switched off.
    private func current(_ topics: [String], _ recalls: [Item]) -> Pick {
        switch model.picks[audience] ?? .today {
        case .topic(let name) where !topics.contains(name): .today
        case .recalls where recalls.isEmpty: .today
        case let pick: pick
        }
    }
    private func list(_ pick: Pick, _ recalls: [Item]) -> [Item] {
        switch pick {
        case .today: model.today(audience)
        case .week: model.week(audience)
        case .recalls: recalls
        case .topic(let name): model.topic(name, audience)
        }
    }
    private static func label(_ pick: Pick) -> String {
        switch pick {
        case .today: "Today"
        case .week: "This week"
        case .recalls: "FDA recalls"
        case .topic(let name): Topics.label(name)
        }
    }
    private func title(_ pick: Pick) -> String {
        guard pick == .today else { return Self.label(pick) }
        return switch audience { case .both: "Heart Team"; case .surgery: "Cardiac Surgery"; case .cardiology: "Cardiology" }
    }
    private func lead(_ pick: Pick, _ count: Int) -> String? {
        switch pick {
        case .today where count == 0: nil
        case .today:
            switch audience {
            case .both: "Papers that matter to both sides"
            case .surgery: "New papers in Cardiac Surgery"
            case .cardiology: "New papers in Cardiology"
            }
        case .week: "The best of the last seven days"
        case .recalls: "Class I and Class II recalls of heart devices, posted in the last 60 days"
        case .topic: "Top-ranked papers of the last 14 days"
        }
    }
}

/// Cardiac Surgery or Cardiology, at the top of the Specialty tab. The app remembers the side.
private struct SideSwitch: View {
    @Environment(BriefModel.self) private var model
    var body: some View {
        HStack(spacing: 0) {
            side("Cardiac Surgery", .surgery)
            side("Cardiology", .cardiology)
        }
        .overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: 1.5))
        .plainRow().padding(.top, 14)
    }
    private func side(_ title: String, _ side: Audience) -> some View {
        let on = model.library.side == side
        return Button { model.show(side) } label: {
            Text(title).font(.label(14, .subheadline)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(on ? Ink.paper : Ink.ink).background(on ? Ink.ink : Ink.paper).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("side-\(side.rawValue)")
    }
}

struct JournalsView: View {
    @Environment(BriefModel.self) private var model
    @State private var picked = "All"
    @State private var choosing = false

    var body: some View {
        let on = model.journalsOn, shelf = on.contains { $0.id == picked } ? picked : "All"
        let items = model.journal(shelf == "All" ? nil : shelf)
        Shell(tab: .journals, first: items.first?.id) { paper in
            PaperList {
                Heading("Journals", "New papers from the last 30 days")
                Button("Choose journals (\(on.count) of \(model.journals.count) on)") { choosing = true }.buttonStyle(SquareButton())
                    .plainRow().padding(.bottom, 12)
                ScrollChips(options: ["All"] + on.map(\.id), on: { $0 == shelf }, label: { $0 }) { picked = $0 }
                    .plainRow().padding(.bottom, 10)
                if items.isEmpty { Empty(shelf == "All" ? "Nothing new from the journals you have on." : "PubMed has not listed any new \(shelf) studies with an abstract in the last 30 days.") }
                ForEach(items) { PaperRow(item: $0, picked: paper) }
            }
        }
        .sheet(isPresented: $choosing) { MyBriefView(journalsFirst: true) }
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
    let dismiss: () -> Void
    let open: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(Ink.red).frame(width: 4)
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.alertLine).font(.label(11.5)).tracking(0.6).textCase(.uppercase).foregroundStyle(Ink.red).lineLimit(1)
                    Text(item.title).font(.semi(15)).foregroundStyle(Ink.ink).lineLimit(item.isRecall ? 3 : 2).multilineTextAlignment(.leading)
                }
                .padding(.leading, 12).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Ink.soft)
                    .frame(width: 44).frame(minHeight: 44, maxHeight: .infinity).contentShape(Rectangle())
            }
            .accessibilityLabel("Dismiss alert").accessibilityIdentifier("dismiss-alert")
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true) // or the list squeezes long titles to one line
        .background(Ink.redBack)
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
    /// Under Specialty a shared paper shows that reader's line only. The open paper has both.
    var side = Audience.both
    @Environment(BriefModel.self) private var model
    @Environment(\.shownPaper) private var shownPaper

    init(item: Item, rank: Int? = nil, picked: Binding<String?>, note: String = "", side: Audience = .both) {
        self.item = item; self.rank = rank; _picked = picked; self.note = note; self.side = side
    }

    var body: some View {
        let read = model.isRead(item.id), saved = model.library.action(item.id) == .save
        Button { picked = item.id } label: {
            VStack(alignment: .leading, spacing: 0) {
                Rectangle().fill(Ink.line).frame(height: 1)
                HStack(alignment: .top, spacing: 0) {
                    if let rank {
                        Text("\(rank)").font(.heading(30)).tracking(-1.2).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(Ink.red).frame(width: 44, alignment: .leading).offset(y: -4)
                            .accessibilityLabel("Number \(rank)")
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        MetaLine(item: item).lineLimit(1)
                        Text(item.title).font(.strong(18)).foregroundStyle(read ? Ink.muted : Ink.ink).lineSpacing(1)
                        if let summary = item.summary, item.forSurgeon != nil {
                            (Text("AI: ").font(.semi(15)).foregroundStyle(Ink.muted) + Text(summary)).font(.text(15)).foregroundStyle(Ink.soft)
                            SideLines(item: item, size: 15, side: side).padding(.vertical, 4)
                        } else if let why = item.why ?? item.summary {
                            (Text("AI: ").font(.semi(15)).foregroundStyle(Ink.muted) + Text(why)).font(.text(15)).foregroundStyle(Ink.soft).lineLimit(4)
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
            ForEach(options, id: \.self) { Chip(text: label($0), active: on($0), option: $0, tap: tap) }
        }
    }
}

/// One row of chips that scrolls sideways, for long lists above the papers.
struct ScrollChips<Option: Hashable>: View {
    let options: [Option]
    let on: (Option) -> Bool
    let label: (Option) -> String
    let tap: (Option) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) { ForEach(options, id: \.self) { Chip(text: label($0), active: on($0), option: $0, tap: tap) } }
        }
    }
}

struct Chip<Option>: View {
    let text: String
    let active: Bool
    let option: Option
    let tap: (Option) -> Void
    var body: some View {
        Button { tap(option) } label: {
            Text(text).font(.label(12.5)).tracking(0.5).textCase(.uppercase).lineLimit(1)
                .padding(.horizontal, 11).frame(minHeight: 38)
                .foregroundStyle(active ? Ink.paper : Ink.soft).background(active ? Ink.ink : Ink.paper)
                .overlay(Rectangle().strokeBorder(active ? Ink.ink : Ink.line, lineWidth: 1.5)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// What a shared paper means for each reader: red for surgery, blue for cardiology.
struct SideLines: View {
    let item: Item
    let size: CGFloat
    var side = Audience.both
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if side != .cardiology, let text = item.forSurgeon { line("For the surgeon", text, Ink.red) }
            if side != .surgery, let text = item.forCardiologist { line("For the cardiologist", text, Ink.topic) }
        }
    }
    private func line(_ title: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 0) {
            Rectangle().fill(color).frame(width: 3)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.label(12)).tracking(0.6).textCase(.uppercase).foregroundStyle(color)
                Text(text).font(.text(size)).foregroundStyle(Ink.ink).multilineTextAlignment(.leading)
            }
            .padding(.leading, 10)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct SmallButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.label(13, .subheadline)).lineLimit(1).fixedSize()
            .padding(.horizontal, 11).frame(minHeight: 34).foregroundStyle(Ink.ink)
            .overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: 1.5))
            .padding(.vertical, 5).contentShape(Rectangle()).opacity(configuration.isPressed ? 0.6 : 1)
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
