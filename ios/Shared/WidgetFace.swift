import SwiftUI
import WidgetKit

/// What the widget draws, apart from the widget itself so the tests can picture it.
struct WidgetFace: View {
    let items: [Item]
    let family: WidgetFamily

    var body: some View {
        Group {
            if let top = items.first {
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
                        ForEach(Array(items.prefix(family == .systemLarge ? 6 : 3).enumerated()), id: \.element.id) { i, item in
                            Link(destination: Self.link(item)) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("\(i + 1)").font(.heading(16)).foregroundStyle(Ink.red).frame(width: 14, alignment: .leading)
                                    Text(item.title).font(.semi(13)).foregroundStyle(Ink.ink).lineLimit(family == .systemLarge ? 2 : 1)
                                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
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
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Today").font(.heading(17)).textCase(.uppercase).foregroundStyle(Ink.ink)
            Rectangle().fill(Ink.ink).frame(height: 2)
        }
    }
    static func link(_ item: Item) -> URL { URL(string: "dailybrief://paper/\(item.id)")! }
}
