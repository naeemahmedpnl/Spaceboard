import SwiftUI
import SpaceboardCore

struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    enum Step: Int, CaseIterable { case welcome, labels, folders, access }
    @State private var step: Step = .welcome

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { s in
                    Capsule().fill(s.rawValue <= step.rawValue ? Theme.accent : Color.primary.opacity(0.1)).frame(height: 4)
                }
            }
            .padding(.horizontal, 28).padding(.top, 22)

            Group {
                switch step {
                case .welcome: welcome
                case .labels: labels
                case .folders: folders
                case .access: access
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(28)

            Divider()
            HStack {
                if step != .welcome { Button("Back") { step = Step(rawValue: step.rawValue - 1)! } }
                Spacer()
                if step == .access {
                    Button("Start Scanning") { model.finishOnboarding() }
                        .buttonStyle(.borderedProminent).tint(Theme.accent).keyboardShortcut(.defaultAction)
                } else {
                    Button("Continue") { step = Step(rawValue: step.rawValue + 1)! }
                        .buttonStyle(.borderedProminent).tint(Theme.accent).keyboardShortcut(.defaultAction)
                }
            }
            .padding(16)
        }
        .frame(width: 620, height: 540)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            BoardMark().frame(width: 56, height: 56)
            Text("Welcome to Spaceboard").font(.system(size: 28, weight: .bold, design: .rounded))
            Text("Find the space your dev tools left behind.").font(.title3).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 12) {
                Point(symbol: "brain", title: "Knows your projects",
                      text: "Spaceboard reads your projects to learn which Xcode, Android, Gradle, Flutter and Node versions you actually use, then labels everything else.")
                Point(symbol: "hand.raised", title: "You decide every item",
                      text: "Scanning never changes anything. Nothing is removed until you review it, and everything goes to the Trash first.")
                Point(symbol: "lock", title: "Stays on your Mac", text: "No account, no network. Nothing leaves this computer.")
            }
        }
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Every item gets a label").font(.title2.weight(.bold))
            Text("Labels tell you what happens if you clean it. Only Safe items are marked to clean at first.").foregroundStyle(.secondary)
            ForEach(SafetyLevel.allCases) { l in
                HStack(alignment: .top, spacing: 12) {
                    SafetyBadge(level: l).frame(width: 120, alignment: .leading)
                    Text(l.meaning)
                }
            }
        }
    }

    private var folders: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Where are your projects?").font(.title2.weight(.bold))
            Text("Spaceboard reads project settings to see which SDKs, Gradle versions and simulators are still in use. It already checks the folders in your home folder.")
                .foregroundStyle(.secondary)
            Card(padding: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    if model.extraFolders.isEmpty {
                        Text("Only folders in your home folder are checked for projects.").font(.callout).foregroundStyle(.secondary)
                    }
                    ForEach(model.extraFolders, id: \.self) { f in
                        HStack {
                            Image(systemName: "folder").foregroundStyle(Theme.accent)
                            Text(f).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button { model.extraFolders.removeAll { $0 == f } } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless).help("Stop checking this folder")
                        }
                    }
                }
            }
            Button { model.addFolder() } label: { Label("Add Folder…", systemImage: "plus") }
            Text("Add folders outside your home folder, like an external drive with projects.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var access: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Full Disk Access").font(.title2.weight(.bold))
            Text("macOS protects folders like Desktop, Documents, Mail downloads, iPhone backups and chat media. Without Full Disk Access, macOS asks about each one during the scan, and some stay hidden.")
                .foregroundStyle(.secondary)
            Card(padding: 14) {
                HStack(spacing: 12) {
                    Image(systemName: model.hasFullDiskAccess ? "checkmark.shield.fill" : "lock.shield")
                        .font(.title).foregroundStyle(model.hasFullDiskAccess ? .green : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.hasFullDiskAccess ? "Full Disk Access is on" : "Full Disk Access is off").font(.headline)
                        Text(model.hasFullDiskAccess ? "Spaceboard can see every folder it checks." : "Some items will be missing from the scan.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Check Again") { model.hasFullDiskAccess = AppModel.checkFullDiskAccess() }
                }
            }
            if !model.hasFullDiskAccess {
                VStack(alignment: .leading, spacing: 6) {
                    Button("Open Privacy & Security Settings") { model.openFullDiskAccessSettings() }
                    Text("1. Turn on Spaceboard (use + if it isn't listed).").font(.callout)
                    Text("2. If macOS asks, quit and reopen Spaceboard.").font(.callout)
                }
            }
            Text("You can skip this. If macOS asks for access to a folder, answer it to continue.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct Point: View {
    var symbol: String
    var title: String
    var text: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
