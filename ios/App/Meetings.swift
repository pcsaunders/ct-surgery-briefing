import EventKit
import EventKitUI
import SwiftUI
import UserNotifications

// MARK: Reminders

/// Reminders before the deadlines of followed meetings. They are scheduled on the device, like the Friday reminder.
enum MeetingReminders {
    static let prefix = "meeting-"
    static let daysBefore = [14, 2]
    /// iOS keeps at most 64 waiting notifications for an app.
    static let most = 50

    struct Plan: Equatable {
        var id: String
        var title: String
        var body: String
        var at: Date
    }

    static func plan(_ meetings: [Meeting], following: Set<String>, kinds: Set<String>, now: Date, calendar: Calendar = .current) -> [Plan] {
        var plans: [Plan] = []
        for meeting in meetings where following.contains(meeting.id) {
            for deadline in meeting.deadlines where kinds.contains(deadline.kind) {
                guard let day = Day.local(deadline.date, calendar) else { continue }
                for days in daysBefore {
                    guard let before = calendar.date(byAdding: .day, value: -days, to: day), let at = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: before), at > now else { continue }
                    plans.append(Plan(id: "\(prefix)\(meeting.id)|\(days)|\(deadline.label)", title: "\(meeting.name) deadline",
                                      body: "\(deadline.label): \(Day.short(deadline.date)), in \(days == 14 ? "two weeks" : "two days"). Confirm on the official page.", at: at))
                }
            }
        }
        return Array(plans.sorted { ($0.at, $0.id) < ($1.at, $1.id) }.prefix(most))
    }

    /// The meeting a tapped reminder belongs to.
    static func meeting(from id: String) -> String? { id.hasPrefix(prefix) ? id.dropFirst(prefix.count).split(separator: "|").first.map(String.init) : nil }

    /// Replaces every waiting reminder, so a changed date or an unfollowed meeting leaves nothing behind.
    static func sync(_ plans: [Plan]) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for plan in plans {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = .default
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: plan.at)
            try? await center.add(UNNotificationRequest(identifier: plan.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}

// MARK: Lists

/// Journals or Meetings, at the top of the Journals tab.
struct PageSwitch: View {
    @Environment(BriefModel.self) private var model
    var body: some View {
        HStack(spacing: 0) {
            side("Journals", false)
            side("Meetings", true)
        }
        .overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: 1.5))
        .plainRow().padding(.top, 14)
    }
    private func side(_ title: String, _ meetings: Bool) -> some View {
        let on = model.showsMeetings == meetings
        return Button { model.showsMeetings = meetings } label: {
            Text(title).font(.label(14, .subheadline)).frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(on ? Ink.paper : Ink.ink).background(on ? Ink.ink : Ink.paper).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier(meetings ? "page-meetings" : "page-journals")
    }
}

struct MeetingList: View {
    @Binding var picked: String?
    @Environment(BriefModel.self) private var model
    @State private var side = Audience.both

    var body: some View {
        let due = model.due.prefix(4), all = model.meetings, shown = all.filter { side == .both || $0.side == side.rawValue || $0.side == Audience.both.rawValue }
        if model.feed == nil {
            LoadingRow()
        } else {
            Heading("Meetings", "Follow a meeting to be reminded two weeks and two days before each deadline")
            if !due.isEmpty {
                SubHeading("Your next deadlines")
                ForEach(due) { item in
                    Button { picked = item.meeting.id } label: { DeadlineRow(title: item.meeting.name, label: item.deadline.label, date: item.deadline.date, left: model.daysLeft(item.deadline.date)) }
                        .buttonStyle(.plain).plainRow()
                }
                SubHeading("All meetings")
            }
            Chips(options: [Audience.both, .surgery, .cardiology], on: { $0 == side }, label: { $0 == .both ? "All" : $0 == .surgery ? "Surgery" : "Cardiology" }) { side = $0 }
                .plainRow().padding(.vertical, 8)
            if shown.isEmpty { Empty("No meetings are listed right now.") }
            ForEach(shown) { MeetingRow(meeting: $0, overlaps: model.overlaps($0), picked: $picked) }
        }
    }
}

private struct MeetingRow: View {
    let meeting: Meeting
    let overlaps: [Meeting]
    @Binding var picked: String?
    @Environment(\.shownPaper) private var shown

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Ink.line).frame(height: 1)
            HStack(spacing: 10) {
                Button { picked = meeting.id } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Day.part(meeting.start, "MMM")).font(.label(13)).foregroundStyle(Ink.red)
                            Text(Day.part(meeting.start, "d")).font(.heading(22, .title3)).foregroundStyle(Ink.ink)
                        }
                        .frame(minWidth: 42, alignment: .leading).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(meeting.name).font(.strong(17)).foregroundStyle(Ink.ink)
                            Text("\(meeting.city), \(meeting.dates)").font(.text(14, .subheadline)).foregroundStyle(Ink.muted)
                            if !overlaps.isEmpty { Text(Meeting.overlapLine(overlaps)).font(.text(14, .subheadline)).foregroundStyle(Ink.red) }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityIdentifier("meeting")
                FollowButton(meeting: meeting)
            }
            .padding(.vertical, 10)
        }
        .background { if shown == meeting.id { Ink.line.opacity(0.35).padding(.horizontal, -16) } }
        .plainRow()
    }
}

private struct DeadlineRow: View {
    var title: String?
    let label: String
    let date: String
    let left: Int
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                if let title { Text(title).font(.strong(16)) }
                Text(label).font(.text(16))
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(Day.short(date)).font(.strong(16)).foregroundStyle(left <= BriefModel.soon ? Ink.red : Ink.ink)
                Text(Self.count(left)).font(.text(14, .subheadline)).foregroundStyle(Ink.muted)
            }
        }
        .foregroundStyle(Ink.ink).padding(.vertical, 10).frame(minHeight: 48)
        .overlay(alignment: .bottom) { Rectangle().fill(Ink.line).frame(height: 1) }
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
    static func count(_ left: Int) -> String { left == 0 ? "Today" : left == 1 ? "Tomorrow" : "\(left) days" }
}

private struct FollowButton: View {
    let meeting: Meeting
    @Environment(BriefModel.self) private var model
    var body: some View {
        let on = model.library.meetings.contains(meeting.id)
        Button(on ? "Following" : "Follow") { model.toggleMeeting(meeting.id) }
            .buttonStyle(FollowStyle(on: on)).accessibilityLabel("\(on ? "Following" : "Follow") \(meeting.name)").accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct FollowStyle: ButtonStyle {
    let on: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.label(13, .subheadline)).lineLimit(1).fixedSize()
            .padding(.horizontal, 11).frame(minHeight: 44).foregroundStyle(on ? Ink.paper : Ink.ink).background(on ? Ink.ink : Ink.paper)
            .overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: 1.5)).contentShape(Rectangle()).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// On the front page, only while a deadline of a followed meeting is near.
struct DeadlineNotice: View {
    let due: BriefModel.Due
    let left: Int
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(due.meeting.name) deadline").font(.strong(16))
                Text("\(due.deadline.label): \(Day.short(due.deadline.date)) (\(DeadlineRow.count(left).lowercased()))").font(.text(15))
            }
            .foregroundStyle(Ink.ink).multilineTextAlignment(.leading).padding(.horizontal, 13).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: 1.5)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityIdentifier("deadline-notice")
    }
}

// MARK: One meeting

struct MeetingView: View {
    let meeting: Meeting
    @Environment(BriefModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var adding = false

    var body: some View {
        let following = model.library.meetings.contains(meeting.id), overlaps = model.overlaps(meeting), deadlines = model.deadlines(meeting)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(meeting.name) \(meeting.start.prefix(4))").font(.heading(30)).tracking(-0.9).foregroundStyle(Ink.ink).accessibilityAddTraits(.isHeader)
                    Text(meeting.full).font(.text(17)).foregroundStyle(Ink.soft)
                    Text("\(meeting.dates), \(meeting.city)").font(.strong(17)).foregroundStyle(Ink.ink)
                    if !overlaps.isEmpty { Text(Meeting.overlapLine(overlaps)).font(.text(16)).foregroundStyle(Ink.red) }
                }
                Flow(spacing: 8) {
                    FollowButton(meeting: meeting)
                    Button("Add to calendar") { adding = true }.buttonStyle(SquareButton()).accessibilityIdentifier("add-to-calendar")
                    if let url = meeting.link { Link("Official page", destination: url).buttonStyle(SquareButton()) }
                }
                PageSection("Deadlines") {
                    if deadlines.isEmpty { Text(meeting.deadlines.isEmpty ? "None listed on the official page when it was checked." : "The listed deadlines have passed.").font(.text(16)).foregroundStyle(Ink.soft) }
                    VStack(spacing: 0) { ForEach(deadlines, id: \.self) { DeadlineRow(label: $0.label, date: $0.date, left: model.daysLeft($0.date)) } }
                    if let note = meeting.note { Text(note).font(.text(15)).foregroundStyle(Ink.muted) }
                }
                if following {
                    PageSection("Remind me") {
                        kind("Registration and rates", Meeting.registration)
                        kind("Submissions", Meeting.submission)
                        Text("Two weeks and two days before, at 9 AM. These switches apply to every meeting you follow.").font(.text(14)).foregroundStyle(Ink.muted)
                        if model.remindersBlocked {
                            Text("Notifications are off for this app, so no reminder will arrive.").font(.text(14)).foregroundStyle(Ink.red)
                            Button("Open iOS Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(SquareButton())
                        }
                    }
                }
                Text("Dates checked \(Day.label(meeting.checked) ?? meeting.checked). They can change, so confirm on the official page before you book or submit.").font(.text(14)).foregroundStyle(Ink.muted)
            }
            .foregroundStyle(Ink.ink).padding(20).frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity)
        }
        .background(Ink.paper)
        .sheet(isPresented: $adding) { CalendarSheet(meeting: meeting) { adding = false }.ignoresSafeArea() }
    }

    private func kind(_ title: String, _ kind: String) -> some View {
        Toggle(isOn: Binding(get: { model.library.deadlineKinds.contains(kind) }, set: { model.setDeadlineKind(kind, on: $0) })) { Text(title).font(.text(16)) }.tint(Ink.topic)
    }
}

/// Apple's own event form, filled in. The reader saves it, so the app never reads the calendar.
private struct CalendarSheet: UIViewControllerRepresentable {
    let meeting: Meeting
    let done: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }
    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore(), event = EKEvent(eventStore: store), form = EKEventEditViewController()
        event.title = "\(meeting.name) \(meeting.start.prefix(4))"
        event.location = meeting.city
        event.isAllDay = true
        event.startDate = Day.local(meeting.start) ?? .now
        event.endDate = Day.local(meeting.end) ?? event.startDate
        event.url = meeting.link
        form.eventStore = store
        form.event = event
        form.editViewDelegate = context.coordinator
        return form
    }
    func updateUIViewController(_ form: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let done: () -> Void
        init(done: @escaping () -> Void) { self.done = done }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) { done() }
    }
}
