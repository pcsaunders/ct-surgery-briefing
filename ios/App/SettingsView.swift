import SwiftUI

enum AppInfo {
    static func value(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }
    static var name: String { value("BriefName") }
    static var version: String { "\(value("CFBundleShortVersionString")) (\(value("CFBundleVersion")))" }
    static func link(_ key: String) -> URL? { URL(string: value(key)).flatMap { $0.scheme == "https" ? $0 : nil } }
    static let notice = "For physicians and other health professionals. It points to published research and is not medical advice. Summaries are written by AI from the abstract only and can be wrong, so check the source and use your own judgment before any clinical decision. If you are a patient, talk with your doctor before making a medical decision."
}

struct TopicPicker: View {
    @Environment(BriefModel.self) private var model
    var body: some View {
        Chips(options: Topics.choices, on: { model.library.topics.contains($0) }, label: Topics.label) { model.toggleTopic($0) }
    }
}

/// Topics to rank higher and journals to draw from, both kept on the device.
struct MyBriefView: View {
    var journalsFirst = false
    @Environment(BriefModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("look") private var look = Look.auto

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack {
                    Text("My brief").font(.heading(30)).tracking(-0.9).textCase(.uppercase).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Done") { dismiss() }.buttonStyle(SquareButton())
                }
                if journalsFirst { journals; topics } else { topics; journals }
                Text("Your choices stay on this device. The widget shows the general list.").font(.text(14)).foregroundStyle(Ink.muted)
            }
            .foregroundStyle(Ink.ink).padding(20)
        }
        .background(Ink.paper).preferredColorScheme(look.scheme).readerTextSize()
    }

    private var topics: some View {
        PageSection("Topics to rank higher") {
            Text("Papers on these topics move up. You still see the rest.").font(.text(15)).foregroundStyle(Ink.soft)
            TopicPicker()
        }
    }

    private var journals: some View {
        PageSection("Journals to draw from") {
            Text("Papers from a journal you turn off leave your lists. Saved papers, alerts and FDA recalls stay.").font(.text(15)).foregroundStyle(Ink.soft)
            if model.journals.isEmpty { Text("The journals appear once the brief has loaded.").font(.text(15)).foregroundStyle(Ink.muted) }
            ForEach(["Surgery", "Cardiology", "General"], id: \.self) { group in
                let list = model.journals.filter { $0.group == group }, ids = list.map(\.id)
                if !list.isEmpty {
                    let anyOn = ids.contains { !model.library.journalsOff.contains($0) }
                    HStack {
                        Text(group).font(.strong(17)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button(anyOn ? "Turn all off" : "Turn all on") { model.setJournals(ids, on: !anyOn) }.font(.semi(15)).underline().foregroundStyle(Ink.topic)
                            .frame(minHeight: 44).accessibilityLabel("\(anyOn ? "Turn all off" : "Turn all on"), \(group)")
                    }
                    .padding(.top, 6)
                    ForEach(list) { journal in
                        Toggle(isOn: Binding(get: { !model.library.journalsOff.contains(journal.id) }, set: { model.setJournals([journal.id], on: $0) })) {
                            Text(journal.name).font(.text(16))
                        }
                        .tint(Ink.topic)
                    }
                }
            }
        }
    }
}

struct WelcomeView: View {
    let done: () -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(AppInfo.name).font(.heading(38, .largeTitle)).tracking(-1.3).textCase(.uppercase).foregroundStyle(Ink.ink).accessibilityAddTraits(.isHeader)
                Text("New Cardiac Surgery and Cardiology papers, ranked every morning. The first list holds the papers that matter to both sides, with a line for each.").font(.text(17)).foregroundStyle(Ink.soft)
                Rectangle().fill(Ink.ink).frame(height: 3)
                Text("Topics to rank higher").font(.heading(20, .title3)).tracking(-0.5).textCase(.uppercase).foregroundStyle(Ink.ink)
                TopicPicker()
                Text("Optional. You still see every topic, and you can change topics and journals any time under My brief.").font(.text(14)).foregroundStyle(Ink.muted)
                Rectangle().fill(Ink.line).frame(height: 1)
                Text(AppInfo.notice).font(.text(14)).foregroundStyle(Ink.soft)
                Text("No account. Your saves, notes and ranking stay on this device.").font(.semi(15)).foregroundStyle(Ink.ink)
            }
            .padding(24).padding(.top, 16)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: done) { Text("Start reading").frame(maxWidth: .infinity) }.buttonStyle(SquareButton(filled: true)).padding(20).background(Ink.paper)
        }
        .background(Ink.paper).readerTextSize()
    }
}

struct SettingsView: View {
    @Environment(BriefModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage("look") private var look = Look.auto
    @AppStorage("textSize") private var size = TextSize.auto
    @AppStorage("friday") private var friday = false
    @AppStorage("fridayMinutes") private var minutes = 450
    @AppStorage(RecallAlerts.key) private var recallAlerts = false
    @State private var blocked = false
    @State private var recallsBlocked = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack {
                    Text("Settings").font(.heading(30)).tracking(-0.9).textCase(.uppercase).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Done") { dismiss() }.buttonStyle(SquareButton())
                }
                group("Friday reminder") {
                    Toggle(isOn: $friday) { Text("Remind me to read on Fridays").font(.text(16)) }.tint(Ink.topic)
                    if friday { DatePicker(selection: time, displayedComponents: .hourAndMinute) { Text("Time").font(.text(16)) } }
                    if blocked { fixInSettings("Notifications are off for this app. Turn them on in iOS Settings to get the reminder.") }
                }
                group("Recall alerts") {
                    Toggle(isOn: $recallAlerts) { Text("Alert me to FDA Class I recalls").font(.text(16)) }.tint(Ink.topic)
                    Text("A notification when a new Class I recall, the most serious type, appears for the heart devices this app follows. Nothing else is sent.").font(.text(15)).foregroundStyle(Ink.soft)
                    Text("This device checks a few times a day, when iOS allows it. An alert can come late, and checks stop if you swipe the app closed until you open it again. Do not rely on it as your only notice.").font(.text(14)).foregroundStyle(Ink.muted)
                    if recallsBlocked {
                        fixInSettings("Notifications are off for this app. Turn them on in iOS Settings to get recall alerts.")
                    } else if recallAlerts, UIApplication.shared.backgroundRefreshStatus != .available {
                        fixInSettings("Background App Refresh is off, so the app cannot check for recalls while it is closed.")
                    }
                }
                group("Text size") {
                    Chips(options: TextSize.allCases, on: { $0 == size }, label: \.rawValue) { size = $0 }
                    Text("Auto follows the text size set on this device.").font(.text(14)).foregroundStyle(Ink.muted)
                }
                group("Look") { Chips(options: Look.allCases, on: { $0 == look }, label: \.rawValue) { look = $0 } }
                if model.library.skippedCount > 0 {
                    group("Skipped papers") {
                        Text("\(model.library.skippedCount) skipped. Clearing them shows them again and resets what skipping taught the ranking.").font(.text(15)).foregroundStyle(Ink.soft)
                        Button("Clear skipped") { model.clearSkipped() }.buttonStyle(SquareButton())
                    }
                }
                group("How it works") {
                    Text("Papers: new studies with an abstract from the journals listed under My brief, and the strongest heart papers from the rest of PubMed. Congenital, pediatric and general thoracic papers are left out.")
                    Text("Ranking: for a paper with a summary, AI scores the abstract, and that score is about two thirds of its rank. Study design, journal and topic make up the rest. Papers without a summary are ranked on those alone. AI also sorts papers by topic, study type and reader: both sides, surgery or cardiology. Neither side's journals fill more than five of the eight places on the Heart Team list. The Surgery and Cardiology tabs also show shared papers, in at most five of their eight places. Newer papers rise. The topics and journals you pick, and what you save or skip, then adjust the order on this device.")
                    Text("Alerts: AI picks the papers marked \u{201C}Could change practice\u{201D} from guidelines, randomized trials and meta-analyses. Fixed rules add other alerts, including every FDA Class I recall listed here. No person checks them first.")
                    Text("Summaries: AI reads the abstract, never the full paper, and writes the finding, the main limitation and, for shared papers, a line for the surgeon and a line for the cardiologist. No person checks each one. Every paper links to its source.")
                    Text("Recalls: device recalls from the FDA, shown in the FDA's own wording and shortened when long. The FDA notice has every model and lot number.")
                    Text("Meetings: dates and deadlines come from each society's own site and can change. The day of the last check is shown with each meeting. Reminders are set on this device.")
                }
                .font(.text(15))
                group("About") {
                    Text(AppInfo.notice)
                    Text("Paper records come from PubMed, courtesy of the U.S. National Library of Medicine, and may not be the most current version there. Recalls come from the FDA.")
                    Text("This app is not affiliated with or endorsed by the National Library of Medicine, the FDA, or any journal or society.")
                    Text("No account and no tracking. Your saves, notes, ranking and followed meetings stay on this device.")
                    if let url = AppInfo.link("PrivacyURL") { Link("Privacy policy", destination: url).buttonStyle(SquareButton()) }
                    if let url = AppInfo.link("SupportURL") { Link("Support", destination: url).buttonStyle(SquareButton()) }
                    Text("Version \(AppInfo.version). Typefaces: Archivo and Instrument Sans, SIL Open Font License.").font(.text(13, .caption)).foregroundStyle(Ink.muted)
                }
                .font(.text(15))
            }
            .foregroundStyle(Ink.ink).padding(20)
        }
        .background(Ink.paper).preferredColorScheme(look.scheme).readerTextSize()
        .onChange(of: friday) { update() }
        .onChange(of: minutes) { update() }
        .onChange(of: recallAlerts) {
            guard recallAlerts else { return RecallAlerts.turnOff() }
            Task {
                recallsBlocked = !(await RecallAlerts.turnOn(model.feed))
                if recallsBlocked { recallAlerts = false }
            }
        }
    }

    @ViewBuilder private func fixInSettings(_ text: String) -> some View {
        Text(text).font(.text(14)).foregroundStyle(Ink.red)
        Button("Open iOS Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(SquareButton())
    }

    private var time: Binding<Date> {
        Binding(get: { Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now },
                set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); minutes = (c.hour ?? 7) * 60 + (c.minute ?? 30) })
    }

    private func update() {
        guard friday else { return Reminder.cancel() }
        Task {
            blocked = !(await Reminder.schedule(minutes: minutes))
            if blocked { friday = false }
        }
    }

    private func group(_ title: String, @ViewBuilder _ content: () -> some View) -> some View { PageSection(title, content: content) }
}

/// A titled part of a settings page.
struct PageSection<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Rectangle().fill(Ink.ink).frame(height: 3)
            Text(title).font(.heading(18, .title3)).tracking(-0.4).textCase(.uppercase).accessibilityAddTraits(.isHeader)
            content
        }
    }
}
