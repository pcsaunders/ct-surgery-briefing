import Foundation
import UserNotifications

/// The Friday reading reminder. It is scheduled on the device, so nothing is sent to a server.
enum Reminder {
    static let id = "friday-review"

    /// Returns false when notifications are turned off for the app.
    static func schedule(minutes: Int) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Friday review"
        content.body = "The best papers of the last seven days are ready."
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: components(minutes: minutes), repeats: true)
        return (try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))) != nil
    }

    static func cancel() { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id]) }

    static func components(minutes: Int) -> DateComponents { DateComponents(hour: minutes / 60, minute: minutes % 60, weekday: 6) }
}
