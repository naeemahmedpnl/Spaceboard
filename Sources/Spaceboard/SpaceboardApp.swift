import AppKit
import SwiftUI
import SpaceboardCore

@main
enum Entry {
    static func main() {
        if CommandLine.arguments.contains("--self-check") {
            SelfCheck.run()
            return
        }
        SpaceboardApp.main()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !UserDefaults.standard.bool(forKey: "showMenuBarExtra")
    }
}

struct SpaceboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel()
    // Kept in AppStorage, not the model: MenuBarExtra writes this binding during updates,
    // and a @Published value there re-renders the whole app in a loop.
    @AppStorage("showMenuBarExtra") private var showMenuBarExtra = true

    var body: some Scene {
        Window("Spaceboard", id: "main") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 980, minHeight: 640)
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Scan") { model.scan() }.keyboardShortcut("r")
                Button("Review Before Cleaning…") { model.showReview = true }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(model.marked.isEmpty)
            }
        }

        MenuBarExtra(isInserted: $showMenuBarExtra) {
            MenuBarPanel().environmentObject(model)
        } label: {
            MenuBarLabel().environmentObject(model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView().environmentObject(model).frame(width: 560, height: 520)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
        } detail: {
            switch model.route ?? .dashboard {
            case .dashboard: DashboardView()
            case .spaceMap: SpaceMapView()
            case .duplicates: DuplicatesView()
            case .profiles: BrowserProfilesView()
            case .history: HistoryView()
            case .group(let g): GroupView(group: g)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { model.showReview = true } label: { Label("Review", systemImage: "trash") }
                    .labelStyle(.titleAndIcon)
                    .disabled(model.marked.isEmpty)
            }
        }
        .onAppear {
            // A sheet asked for before the window exists never shows, so wait a moment.
            if model.needsOnboarding {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { model.showOnboarding = true }
            }
        }
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
        .sheet(isPresented: $model.showReview) { ReviewSheet().environmentObject(model) }
        .sheet(isPresented: $model.showOnboarding) {
            OnboardingView().environmentObject(model).interactiveDismissDisabled()
        }
        .alert("Couldn't undo", isPresented: Binding(get: { model.undoError != nil }, set: { if !$0 { model.undoError = nil } })) {
            Button("OK") { model.undoError = nil }
        } message: { Text(model.undoError ?? "") }
    }
}

struct Sidebar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List(selection: $model.route) {
            SidebarBrand()
            Label { Text("Overview") } icon: { Image(systemName: "square.grid.2x2").foregroundStyle(Theme.accent) }
                .tag(AppModel.Route.dashboard)
            ForEach(RecipeGroup.Section.allCases, id: \.self) { section in
                Section(section.rawValue) {
                    ForEach(RecipeGroup.allCases.filter { $0.section == section }) { g in
                        SidebarGroupRow(group: g).tag(AppModel.Route.group(g))
                    }
                }
            }
            Section("Tools") {
                toolRow("Space Map", "square.grid.3x3.fill", .spaceMap)
                toolRow("Duplicates", "doc.on.doc.fill", .duplicates)
                toolRow("Browser Profiles", "person.crop.rectangle.stack.fill", .profiles)
                toolRow("History", "clock.arrow.circlepath", .history)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) { SidebarDiskFooter() }
    }

    private func toolRow(_ title: String, _ symbol: String, _ route: AppModel.Route) -> some View {
        Label { Text(title) } icon: { Image(systemName: symbol).foregroundStyle(Color(red: 0.45, green: 0.6, blue: 0.95)) }
            .tag(route)
    }
}

struct SidebarBrand: View {
    var body: some View {
        HStack(spacing: 10) {
            BoardMark().frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text("Spaceboard").font(.headline)
                Text("Stays on your Mac").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .selectionDisabled()
    }
}

/// The app mark: four tiles of different sizes.
struct BoardMark: View {
    var body: some View {
        // Tiles of different sizes, like the Space Map, with one empty slot waiting to be freed.
        GeometryReader { g in
            let s = g.size.width, gap = s * 0.07, r = s * 0.09
            let big = s * 0.55, small = (s - big - gap)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: r).fill(Theme.accent)
                    .frame(width: big, height: big)
                RoundedRectangle(cornerRadius: r).fill(Color(red: 0.96, green: 0.75, blue: 0.30))
                    .frame(width: small, height: big * 0.55).offset(x: big + gap)
                RoundedRectangle(cornerRadius: r).fill(Color(red: 0.30, green: 0.75, blue: 0.55))
                    .frame(width: (small - gap) / 2, height: big * 0.45 - gap).offset(x: big + gap, y: big * 0.55 + gap)
                RoundedRectangle(cornerRadius: r).fill(Color(red: 0.55, green: 0.45, blue: 0.98))
                    .frame(width: (small - gap) / 2, height: big * 0.45 - gap).offset(x: big + gap + (small + gap) / 2, y: big * 0.55 + gap)
                RoundedRectangle(cornerRadius: r).fill(Color(red: 0.30, green: 0.55, blue: 0.98))
                    .frame(width: s * 0.3, height: s - big - gap).offset(y: big + gap)
                RoundedRectangle(cornerRadius: r).strokeBorder(Color.white.opacity(0.6), style: StrokeStyle(lineWidth: max(s * 0.025, 1), dash: [s * 0.05]))
                    .frame(width: s - s * 0.3 - gap, height: s - big - gap).offset(x: s * 0.3 + gap, y: big + gap)
            }
        }
    }
}

struct SidebarGroupRow: View {
    @EnvironmentObject var model: AppModel
    var group: RecipeGroup
    var body: some View {
        HStack {
            Label { Text(group.title) } icon: { Image(systemName: group.symbol).foregroundStyle(group.color) }
            Spacer()
            let t = model.total(group)
            if t > 0 { Text(bytes(t)).font(.caption).monospacedDigit().foregroundStyle(.secondary) }
        }
    }
}

struct SidebarDiskFooter: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("MACINTOSH HD").font(.caption2.weight(.bold)).tracking(1)
                Spacer()
                Text("\(Int((model.disk.usedFraction * 100).rounded()))%").font(.caption2.weight(.semibold)).monospacedDigit()
            }
            DiskMeter(disk: model.disk, height: 5)
            Text("\(bytes(model.disk.free)) free of \(bytes(model.disk.total))")
                .font(.caption2).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .padding(10)
    }
}
