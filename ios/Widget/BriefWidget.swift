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
        let papers = (feed?.items ?? []).filter { !$0.isRecall && $0.audience == Audience.both.rawValue }
        let score = Dictionary(papers.map { ($0.id, Ranking.score($0)) }, uniquingKeysWith: { a, _ in a })
        return BriefEntry(date: .now, items: Ranking.today(papers, score: score, groups: feed?.groups ?? [:], now: .now))
    }
}

struct BriefWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "brief", provider: BriefProvider()) { WidgetView(entry: $0) }
            .configurationDisplayName("Today's papers")
            .description("The top-ranked new papers for the whole heart team.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

struct WidgetView: View {
    let entry: BriefEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WidgetFace(items: entry.items, family: family)
            .containerBackground(Ink.paper, for: .widget)
            .widgetURL(entry.items.first.map(WidgetFace.link) ?? URL(string: "dailybrief://team"))
    }
}
