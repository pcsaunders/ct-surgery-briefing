import SwiftUI

enum AppInfo {
    static func value(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }
    static var name: String { value("BriefName") }
    static var version: String { "\(value("CFBundleShortVersionString")) (\(value("CFBundleVersion")))" }
    static func link(_ key: String) -> URL? { URL(string: value(key)).flatMap { $0.scheme == "https" ? $0 : nil } }
    static let email = "cardiacsurgerydailybrief@gmail.com"
    static let notice = "For physicians and other health professionals. It points to published research and is not medical advice. Summaries and quiz questions are written by AI from the abstract only and can be wrong, so check the source and use your own judgment before any clinical decision. If you are a patient, talk with your doctor before making a medical decision."
}

struct TopicPicker: View {
    @Environment(BriefModel.self) private var model
    var body: some View {
        Chips(options: Topics.choices, on: { model.library.topics.contains($0) }, label: Topics.label) { model.toggleTopic($0) }
    }
}

struct WelcomeView: View {
    let done: () -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(AppInfo.name).font(.heading(38, .largeTitle)).tracking(-1.3).textCase(.uppercase).foregroundStyle(Ink.ink).accessibilityAddTraits(.isHeader)
                Text("New cardiac surgery papers, ranked every morning. Save what you want to read, skip what you don't, and the ranking adjusts.").font(.text(17)).foregroundStyle(Ink.soft)
                Rectangle().fill(Ink.ink).frame(height: 3)
                Text("Topics to rank higher").font(.heading(20, .title3)).tracking(-0.5).textCase(.uppercase).foregroundStyle(Ink.ink)
                TopicPicker()
                Text("Optional. You still see every topic, and you can change this in Settings.").font(.text(14)).foregroundStyle(Ink.muted)
                Rectangle().fill(Ink.line).frame(height: 1)
                Text(AppInfo.notice).font(.text(14)).foregroundStyle(Ink.soft)
                Text("No account. Your saves, notes and ranking stay on this device.").font(.semi(15)).foregroundStyle(Ink.ink)
            }
            .padding(24).padding(.top, 16)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: done) { Text("Start reading").frame(maxWidth: .infinity) }.buttonStyle(SquareButton(filled: true)).padding(20).background(Ink.paper)
        }
        .background(Ink.paper)
    }
}

struct SettingsView: View {
    @Environment(BriefModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage("look") private var look = Look.auto
    @AppStorage("friday") private var friday = false
    @AppStorage("fridayMinutes") private var minutes = 450
    @State private var blocked = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack {
                    Text("Settings").font(.heading(30)).tracking(-0.9).textCase(.uppercase).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Done") { dismiss() }.buttonStyle(SquareButton())
                }
                group("Topics to rank higher") { TopicPicker() }
                group("Friday reminder") {
                    Toggle(isOn: $friday) { Text("Remind me to read on Fridays").font(.text(16)) }.tint(Ink.topic)
                    if friday { DatePicker(selection: time, displayedComponents: .hourAndMinute) { Text("Time").font(.text(16)) } }
                    if blocked {
                        Text("Notifications are off for this app. Turn them on in iOS Settings to get the reminder.").font(.text(14)).foregroundStyle(Ink.red)
                        Button("Open iOS Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(SquareButton())
                    }
                }
                group("Look") { Chips(options: Look.allCases, on: { $0 == look }, label: \.rawValue) { look = $0 } }
                if model.library.skippedCount > 0 {
                    group("Skipped papers") {
                        Text("\(model.library.skippedCount) skipped. Clearing them shows them again and resets what skipping taught the ranking.").font(.text(15)).foregroundStyle(Ink.soft)
                        Button("Clear skipped") { model.clearSkipped() }.buttonStyle(SquareButton())
                    }
                }
                group("How it works") {
                    Text("Ranking: for a paper with a summary, AI scores the abstract, and that score is about two thirds of its rank. Study design, journal and topic make up the rest. Papers without a summary are ranked on those alone. AI also sorts summarized papers by topic and study type. Newer papers rise. The topics you pick, and what you save or skip, then adjust the order on this device.")
                    Text("Alerts: AI picks the papers marked \u{201C}Could change practice\u{201D} from guidelines, randomized trials and meta-analyses. Fixed rules add other alerts, including every FDA Class I recall listed here. No person checks them first.")
                    Text("Summaries: AI reads the abstract, never the full paper, and writes the summary, the main limitation and why it may matter. No person checks each one. Every paper links to its source.")
                    Text("Quiz: AI writes up to two questions from the abstract. A second AI check has to reach the same answer without seeing it, or the question is dropped. No person checks them.")
                    Text("Recalls: device recalls from the FDA, shown in the FDA's own wording and shortened when long. The FDA notice has every model and lot number.")
                }
                .font(.text(15))
                group("About") {
                    Text(AppInfo.notice)
                    Text("Papers come from PubMed and recalls from the FDA. This app is not affiliated with or endorsed by either, or by any journal or society.")
                    Text("No account and no tracking. Your saves, notes, quiz answers and ranking stay on this device.")
                    if let url = AppInfo.link("PrivacyURL") { Link("Privacy policy", destination: url).buttonStyle(SquareButton()) }
                    if let url = AppInfo.link("SupportURL") { Link("Support", destination: url).buttonStyle(SquareButton()) }
                    Text("Version \(AppInfo.version). Typefaces: Archivo and Instrument Sans, SIL Open Font License.").font(.text(13, .caption)).foregroundStyle(Ink.muted)
                }
                .font(.text(15))
            }
            .foregroundStyle(Ink.ink).padding(20)
        }
        .background(Ink.paper).preferredColorScheme(look.scheme)
        .onChange(of: friday) { update() }
        .onChange(of: minutes) { update() }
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

    private func group(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Rectangle().fill(Ink.ink).frame(height: 3)
            Text(title).font(.heading(18, .title3)).tracking(-0.4).textCase(.uppercase).accessibilityAddTraits(.isHeader)
            content()
        }
    }
}
