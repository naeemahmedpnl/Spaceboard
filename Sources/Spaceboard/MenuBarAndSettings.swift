import SwiftUI
import SpaceboardCore

struct MenuBarLabel: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("menuBarShowsFreeSpace") private var showsFreeSpace = true
    var body: some View {
        if showsFreeSpace {
            Text("\(Image(systemName: "internaldrive")) \(ByteCountFormatter.string(fromByteCount: model.disk.free, countStyle: .file))")
        } else {
            Image(systemName: "internaldrive")
        }
    }
}

struct MenuBarPanel: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                BoardMark().frame(width: 20, height: 20)
                Text("Spaceboard").font(.headline)
                Spacer()
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("\(bytes(model.disk.free)) free").font(.title2.weight(.bold)).monospacedDigit()
                Text("of \(bytes(model.disk.total))").font(.caption).foregroundStyle(.secondary)
                DiskMeter(disk: model.disk, height: 8)
            }
            if model.lastScan != nil {
                HStack {
                    Text("Marked to clean")
                    Spacer()
                    Text(bytes(model.markedTotal)).monospacedDigit()
                }
                .font(.callout)
            }
            Divider()
            HStack {
                Button(model.scanning ? "Scanning…" : "Scan") { model.scan() }.disabled(model.scanning)
                Spacer()
                Button("Open Spaceboard") { open() }.buttonStyle(.borderedProminent).tint(Theme.accent)
            }
            HStack {
                SettingsLink { Text("Settings…") }.buttonStyle(.link)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.link)
            }
            .font(.caption)
        }
        .padding(16)
        .frame(width: 280)
    }

    private func open() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("showMenuBarExtra") private var showMenuBarExtra = true
    @AppStorage("menuBarShowsFreeSpace") private var menuBarShowsFreeSpace = true

    var body: some View {
        Form {
            Section("Menu bar") {
                Toggle("Show Spaceboard in the menu bar", isOn: $showMenuBarExtra)
                Toggle("Show free space next to the icon", isOn: $menuBarShowsFreeSpace)
                    .disabled(!showMenuBarExtra)
            }
            Section {
                ForEach(model.extraFolders, id: \.self) { f in
                    HStack {
                        Text(f).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Stop checking this folder") { model.extraFolders.removeAll { $0 == f } }.buttonStyle(.link)
                    }
                }
                Button("Add Folder…") { model.addFolder() }
            } header: {
                Text("Project folders")
            } footer: {
                Text("Spaceboard always checks the folders in your home folder. Add folders outside it, like an external drive with projects.")
            }
            Section("Always kept") {
                if model.keepRules.isEmpty {
                    Text("Items you choose to always keep show up here.").foregroundStyle(.secondary)
                }
                ForEach(model.keepRules) { r in
                    HStack {
                        Text(r.title)
                        Spacer()
                        Button("Stop always keeping") { model.stopKeeping(r.itemID) }.buttonStyle(.link)
                    }
                }
            }
            Section("Access") {
                HStack {
                    Label(model.hasFullDiskAccess ? "Full Disk Access is on" : "Full Disk Access is off",
                          systemImage: model.hasFullDiskAccess ? "checkmark.shield" : "lock.shield")
                    Spacer()
                    Button("Open Settings") { model.openFullDiskAccessSettings() }
                }
                Button("Run Setup Again") { model.runSetupAgain() }
            }
        }
        .formStyle(.grouped)
        .onAppear { model.hasFullDiskAccess = AppModel.checkFullDiskAccess() }
    }
}
