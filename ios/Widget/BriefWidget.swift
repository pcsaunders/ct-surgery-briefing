import SwiftUI
import WidgetKit

@main
struct BriefWidgets: WidgetBundle { var body: some Widget { BriefWidget() } }

struct BriefEntry: TimelineEntry {
    let date: Date
    var items: [Item] = []
}

/// Downloads the brief itself, so it stays current when the app has not been opened.
/// It shows the general ranking; personal ranking stays inside the app.
struct BriefProvider: TimelineProvider {
    func placeholder(in context: Context) -> BriefEntry { BriefEntry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (BriefEntry) -> Void) {
        Task { completion(await entry()) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<BriefEntry>) -> Void) {
        Task {
            let entry = await entry()
            // After a failure, try again sooner.
            completion(Timeline(entries: [entry], policy: .after(.now + (entry.items.isEmpty ? 1800 : 3 * 3600))))
        }
    }
    private func entry() async -> BriefEntry {
        let client = FeedClient()
        let feed = (try? await client.fetch()) ?? client.cached()
        let papers = (feed?.items ?? []).filter { !$0.isRecall }
        let score = Dictionary(papers.map { ($0.id, Ranking.score($0)) }, uniquingKeysWith: { a, _ in a })
        return BriefEntry(date: .now, items: Ranking.today(papers, score: score, now: .now))
    }
}

struct BriefWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "brief", provider: BriefProvider()) { WidgetView(entry: $0) }
            .configurationDisplayName("Today's papers")
            .description("The top-ranked new papers.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

struct WidgetView: View {
    let entry: BriefEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let top = entry.items.first {
                switch family {
                case .accessoryRectangular:
                    VStack(alignment: .leading) {
                        Text("1 \(Topics.label(top.topic))").font(.headline)
                        Text(top.title).font(.caption).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                case .systemSmall:
                    VStack(alignment: .leading, spacing: 4) {
                        title
                        Text(Topics.label(top.topic)).font(.label(10)).textCase(.uppercase).foregroundStyle(Ink.topic)
                        Text(top.title).font(.strong(13)).foregroundStyle(Ink.ink).lineLimit(5)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                default:
                    VStack(alignment: .leading, spacing: 7) {
                        title
                        ForEach(Array(entry.items.prefix(family == .systemLarge ? 6 : 3).enumerated()), id: \.element.id) { i, item in
                            Link(destination: link(item)) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("\(i + 1)").font(.heading(16)).foregroundStyle(Ink.red).frame(width: 14, alignment: .leading)
                                    Text(item.title).font(.semi(13)).foregroundStyle(Ink.ink).lineLimit(family == .systemLarge ? 2 : 1)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text("Open the app to load today's papers.").font(.semi(13)).foregroundStyle(Ink.soft)
            }
        }
        .containerBackground(Ink.paper, for: .widget)
        .widgetURL(entry.items.first.map(link) ?? URL(string: "dailybrief://today"))
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Today").font(.heading(17)).textCase(.uppercase).foregroundStyle(Ink.ink)
            Rectangle().fill(Ink.ink).frame(height: 2)
        }
    }
    private func link(_ item: Item) -> URL { URL(string: "dailybrief://paper/\(item.id)")! }
}
