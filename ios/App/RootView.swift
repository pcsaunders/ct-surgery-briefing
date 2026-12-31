import StoreKit
import SwiftUI

struct RootView: View {
    @Environment(BriefModel.self) private var model
    @AppStorage("welcomed") private var welcomed = false
    @AppStorage("askedForRating") private var askedForRating = false
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            PapersView(tab: .team, audience: .both).tabItem { Label("Heart Team", systemImage: "heart.text.square") }.tag(Tab.team)
            // A new list for each side, so neither its scroll position nor an open paper carries over.
            PapersView(tab: .specialty, audience: model.library.side).id(model.library.side).tabItem { Label("Specialty", systemImage: "stethoscope") }.tag(Tab.specialty)
            JournalsView().tabItem { Label("Journals", systemImage: "book.closed") }.tag(Tab.journals)
            MeetingsView().tabItem { Label("Meetings", systemImage: "calendar") }.tag(Tab.meetings)
            SavedView().tabItem { Label("Saved", systemImage: "bookmark") }.tag(Tab.saved)
        }
        .overlay(alignment: .bottom) { ToastView().padding(.bottom, 64) }
        .onChange(of: model.saved.count) { _, count in
            guard Self.shouldAskForRating(saved: count, asked: askedForRating) else { return }
            askedForRating = true
            Task {
                try? await Task.sleep(for: .seconds(2)) // let the save finish on screen first
                requestReview()
            }
        }
        .sheet(isPresented: .constant(!welcomed)) { WelcomeView { welcomed = true }.interactiveDismissDisabled() }
    }
}

extension RootView {
    /// Once, and only from someone who has found several papers worth keeping.
    static func shouldAskForRating(saved: Int, asked: Bool) -> Bool { !asked && saved >= 5 }
}

private struct ToastView: View {
    @Environment(BriefModel.self) private var model

    var body: some View {
        if let toast = model.toast {
            HStack(spacing: 16) {
                Text(toast.text).font(.semi(15))
                if let id = toast.undo {
                    Button("Undo") { model.undo(id) }.font(.label(14)).underline()
                }
            }
            .foregroundStyle(Ink.paper)
            .padding(.horizontal, 18).padding(.vertical, 13)
            .background(Ink.ink)
            .padding(.horizontal, 16)
            .task(id: toast) {
                AccessibilityNotification.Announcement(toast.text).post()
                try? await Task.sleep(for: .seconds(toast.undo == nil ? 2 : 6))
                if !Task.isCancelled, model.toast == toast { model.toast = nil }
            }
        }
    }
}

private struct ShownPaperKey: EnvironmentKey { static let defaultValue: String? = nil }
extension EnvironmentValues {
    /// The paper open beside the list on iPad, so its row can be marked.
    var shownPaper: String? { get { self[ShownPaperKey.self] } set { self[ShownPaperKey.self] = newValue } }
}

/// One tab: a list that pushes the paper on iPhone, and shows it beside the list on iPad.
struct Shell<Content: View>: View {
    let tab: Tab
    /// Shown beside the list on iPad until a paper is picked.
    var first: String?
    @ViewBuilder let content: (Binding<String?>) -> Content
    @State private var picked: String?
    @Environment(BriefModel.self) private var model
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        Group {
            if width == .regular {
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        page.frame(width: min(440, geo.size.width * 0.44))
                        Rectangle().fill(Ink.ink).frame(width: 3).ignoresSafeArea(edges: .bottom)
                        Group {
                            if let id = picked ?? first, let item = model.item(id) { PaperView(item: item).id(id) }
                            else if let id = picked ?? first, let meeting = model.meeting(id) { MeetingView(meeting: meeting).id(id) }
                            else { Text("Pick a paper to read it here.").font(.text(16)).foregroundStyle(Ink.muted) }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            } else {
                NavigationStack {
                    page.toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(item: $picked) { id in
                            if let item = model.item(id) { PaperView(item: item).navigationBarTitleDisplayMode(.inline) }
                            else if let meeting = model.meeting(id) { MeetingView(meeting: meeting).navigationBarTitleDisplayMode(.inline) }
                        }
                }
            }
        }
        .background(Ink.paper)
        .onChange(of: picked) { if let picked, model.meeting(picked) == nil { model.setRead(true, picked) } }
        .onChange(of: model.requested, initial: true) {
            guard let id = model.requested, tab == (model.meeting(id) == nil ? .team : .meetings) else { return }
            model.requested = nil
            if model.item(id) != nil || model.meeting(id) != nil { picked = id }
        }
    }

    private var page: some View {
        VStack(spacing: 0) {
            HeaderBar()
            content($picked).environment(\.shownPaper, width == .regular ? picked ?? first : nil)
        }
        .background(Ink.paper)
    }
}

private struct HeaderBar: View {
    @Environment(BriefModel.self) private var model
    @State private var settings = false
    @State private var choosing = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(AppInfo.name).font(.heading(20, .title3)).tracking(-0.6).textCase(.uppercase)
                        .lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(Ink.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(model.status).font(.text(13, .caption)).foregroundStyle(model.stale ? Ink.red : Ink.muted)
                }
                Spacer(minLength: 8)
                Button("My brief") { choosing = true }.buttonStyle(SmallButton()).accessibilityHint("Choose topics and journals")
                Button { settings = true } label: {
                    Image(systemName: "gearshape.fill").font(.system(size: 19)).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .foregroundStyle(Ink.ink).accessibilityLabel("Settings")
            }
            .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 4)
            Rectangle().fill(Ink.ink).frame(height: 3)
        }
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(isPresented: $choosing) { MyBriefView() }
    }
}
