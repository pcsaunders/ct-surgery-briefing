import SwiftUI
import UserNotifications

@main
struct DailyBriefApp: App {
    @State private var model: BriefModel
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @AppStorage("look") private var look = Look.auto
    @Environment(\.scenePhase) private var phase

    init() {
        let model = Launch.model()
        _model = State(initialValue: model)
        AppDelegate.model = model
        // The system draws the tab bar and controls; give them the brief's type.
        UITabBarItem.appearance().setTitleTextAttributes([.font: UIFont(name: "Archivo-Bold", size: 11) ?? .boldSystemFont(ofSize: 11)], for: .normal)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(look.scheme)
                .readerTextSize()
                .tint(Ink.ink)
                .onOpenURL { model.open($0) }
                .onChange(of: phase, initial: true) {
                    if phase == .active { Task { await model.refresh() } }
                    if phase == .background { RecallAlerts.schedule() }
                }
        }
        .backgroundTask(.appRefresh(RecallAlerts.task)) { await RecallAlerts.check() }
    }
}

enum Look: String, CaseIterable {
    case auto = "Auto", light = "Light", dark = "Dark"
    var scheme: ColorScheme? { self == .auto ? nil : self == .light ? .light : .dark }
}

/// The reader's own text size for this app. Auto follows the size set on the iPhone or iPad.
enum TextSize: String, CaseIterable {
    case auto = "Auto", small = "Small", standard = "Standard", large = "Large", largest = "Largest"
    var type: DynamicTypeSize? {
        switch self {
        case .auto: nil
        case .small: .small
        case .standard: .large // what Apple calls the default
        case .large: .xxLarge
        case .largest: .accessibility1
        }
    }
}

private struct ReaderTextSize: ViewModifier {
    @AppStorage("textSize") private var size = TextSize.auto
    func body(content: Content) -> some View {
        content.transformEnvironment(\.dynamicTypeSize) { if let type = size.type { $0 = type } }
    }
}
extension View {
    /// Needed on every sheet too, since a sheet starts again from the device's size.
    func readerTextSize() -> some View { modifier(ReaderTextSize()) }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor static weak var model: BriefModel?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let id = response.notification.request.identifier
        await MainActor.run {
            if id.hasPrefix(RecallAlerts.prefix) { Self.model?.openRecall(String(id.dropFirst(RecallAlerts.prefix.count))) }
            else if let meeting = MeetingReminders.meeting(from: id) { Self.model?.openMeeting(meeting) }
            else { Self.model?.openFridayReview() }
        }
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner] }
}

/// Debug builds can start with bundled papers and an empty library, for tests and screenshots.
@MainActor
enum Launch {
    static func model() -> BriefModel {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-demo"), let url = Bundle.main.url(forResource: "demo-feed", withExtension: "json"), let feed = try? FeedClient.decode(Data(contentsOf: url)) {
            let file = LibraryFile(url: .temporaryDirectory.appending(path: "demo-library.json"))
            if !args.contains("-keep") { try? FileManager.default.removeItem(at: file.url) }
            // Dec 29, 2026, 12:00 UTC, or Nov 2, 21:00 UTC, on the third day of TCT 2026.
            let now = Date(timeIntervalSince1970: args.contains("-tct") ? 1_793_653_200 : 1_798_545_600)
            return BriefModel(file: file, demo: feed, now: { now })
        }
        #endif
        return BriefModel()
    }
}
