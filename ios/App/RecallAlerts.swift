import BackgroundTasks
import Foundation
import UserNotifications

/// Optional notifications for new FDA Class I recalls. The device downloads the same list as always and decides by itself,
/// so no server learns who asked for alerts. iOS chooses when the check runs.
enum RecallAlerts {
    static let key = "recallAlerts"
    static let prefix = "recall-"
    static var task: String { (Bundle.main.bundleIdentifier ?? "") + ".recalls" }
    private static let seenKey = "recallsSeen"

    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }
    static var seen: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: seenKey) ?? []) }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: seenKey) }
    }

    /// A Class II recall carries no alert. If the FDA raises it to Class I later, it counts as new then.
    static func classOne(_ feed: Feed) -> [Item] { feed.items.filter { $0.isRecall && $0.alert != nil } }
    static func new(in feed: Feed, seen: Set<String>, now: Date) -> [Item] {
        classOne(feed).filter { !seen.contains($0.id) && Day.age($0.entered, now: now) <= 30 }
    }
    static func markSeen(_ feed: Feed) { seen.formUnion(classOne(feed).map(\.id)) }

    static func content(_ item: Item) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "New FDA Class I recall"
        content.body = item.title.replacingOccurrences(of: #"^Class I recall[^:]*: "#, with: "", options: .regularExpression)
        content.sound = .default
        return content
    }

    /// Returns false when notifications are turned off for the app.
    static func turnOn(_ feed: Feed?) async -> Bool {
        guard await Reminder.allowed() else { return false }
        if let feed { markSeen(feed) } // recalls already in the list are not news
        schedule()
        return true
    }
    static func turnOff() { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: task) }

    static func schedule() {
        guard isOn else { return }
        let request = BGAppRefreshTaskRequest(identifier: task)
        request.earliestBeginDate = .now + 4 * 3600
        try? BGTaskScheduler.shared.submit(request)
    }

    static func check(client: FeedClient = FeedClient(), now: Date = .now) async {
        guard isOn else { return }
        schedule() // the next check, whatever happens to this one
        guard let feed = try? await client.fetch() else { return }
        for item in new(in: feed, seen: seen, now: now) {
            let request = UNNotificationRequest(identifier: prefix + item.id, content: content(item), trigger: nil)
            if (try? await UNUserNotificationCenter.current().add(request)) != nil { seen.insert(item.id) }
        }
    }
}
