import SwiftUI
import SpaceboardCore

struct DashboardView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(eyebrow: "Overview", title: "Your Mac",
                           subtitle: "See what's taking space and decide what to keep.")
                if model.lastScan == nil {
                    StartHereCard()
                    if !model.hasFullDiskAccess { AccessBanner() }
                } else {
                    DiskStripCard()
                    if !model.hasFullDiskAccess { AccessBanner() }
                    QuickWinsCard()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                        ForEach(RecipeGroup.allCases.filter { model.total($0) > 0 }) { GroupCard(group: $0) }
                    }
                    SafetyLegendCard()
                }
            }
            .padding(.horizontal, 40).padding(.vertical, 28)
            .frame(maxWidth: 1060, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.canvas)
        .navigationTitle("Spaceboard")
    }
}

/// The first thing you see before any scan.
struct StartHereCard: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Card(padding: 0) {
            HStack(spacing: 28) {
                BoardMark()
                    .padding(14)
                    .frame(width: 116, height: 116)
                    .background(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)], startPoint: .top, endPoint: .bottom),
                                in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.white.opacity(0.12)))
                VStack(alignment: .leading, spacing: 10) {
                    Text("START HERE").font(.caption.weight(.bold)).tracking(1.4).foregroundStyle(Theme.accent)
                    Text("Find the space your\ndev tools left behind").font(.system(size: 26, weight: .bold, design: .rounded))
                    Text("Spaceboard reads your projects to learn which Xcode, Android, Gradle, Flutter and Node versions you actually use, then labels everything else. Nothing is removed until you review it, and everything goes to the Trash first.")
                        .font(.callout).foregroundStyle(.secondary).frame(maxWidth: 520, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.scanning {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(model.phase).font(.callout).foregroundStyle(.secondary)
                        }
                        .padding(.top, 6)
                    } else {
                        Button { model.scan() } label: {
                            Label("Scan My Mac", systemImage: "arrow.clockwise")
                                .font(.callout.weight(.semibold))
                                .padding(.horizontal, 14).padding(.vertical, 7)
                                .foregroundStyle(.black)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 6)
                    }
                }
            }
            .padding(.horizontal, 48).padding(.vertical, 44)
        }
    }
}

struct ScanButton: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if model.scanning {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(model.phase).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
        } else {
            Button { model.scan() } label: {
                Label(model.lastScan == nil ? "Scan" : "Scan Again", systemImage: "arrow.clockwise")
            }
        }
    }
}

struct DiskStripCard: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(bytes(model.disk.free)).font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                        Text("free of \(bytes(model.disk.total))").foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.scanning {
                        VStack(alignment: .trailing, spacing: 4) {
                            ProgressView().controlSize(.small)
                            Text(model.phase).font(.caption).foregroundStyle(.secondary)
                        }
                    } else {
                        VStack(alignment: .trailing, spacing: 6) {
                            Button { model.scan() } label: {
                                Label(model.lastScan == nil ? "Scan My Mac" : "Scan Again", systemImage: "sparkle.magnifyingglass")
                                    .padding(.horizontal, 6)
                            }
                            .buttonStyle(.borderedProminent).controlSize(.large).tint(Theme.accent)
                            if let d = model.lastScan {
                                Text("Scanned \(relativeDate(d)) · \(model.usage.projectCount) projects read")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                DiskMeter(disk: model.disk)
                if model.lastScan != nil {
                    HStack(spacing: 18) {
                        ForEach(SafetyLevel.allCases) { level in
                            HStack(spacing: 6) {
                                Circle().fill(level.color).frame(width: 8, height: 8)
                                Text(level.title).font(.caption)
                                Text(bytes(level == .manual
                                           ? model.items.filter { $0.safety == .manual }.reduce(0) { $0 + $1.sizeBytes }
                                           : model.total(of: level)))
                                    .font(.caption.weight(.semibold)).monospacedDigit()
                            }
                        }
                    }
                }
            }
        }
    }
}

struct AccessBanner: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Card(padding: 14) {
            HStack(spacing: 12) {
                Image(systemName: "lock.shield").font(.title2).foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Full Disk Access is off").font(.headline)
                    Text("Some items will be missing from the scan. If macOS asks for access to a folder, answer it to continue. Full Disk Access avoids these questions.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Open Settings") { model.openFullDiskAccessSettings() }
            }
        }
    }
}

struct QuickWinsCard: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Card {
            HStack(alignment: .center, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Marked to clean").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(bytes(model.markedTotal)).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(model.marked.isEmpty ? "Nothing marked yet" : "\(model.marked.count) items · Files go to the Trash, and History can put them back.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    Button("Review Before Cleaning") { model.showReview = true }
                        .buttonStyle(.borderedProminent).tint(Theme.accent).controlSize(.large)
                        .disabled(model.marked.isEmpty)
                    Menu("Mark…") {
                        Button("Mark safe items to clean") { model.markSafe(includeRedownload: false) }
                        Button("Mark safe and re-download items to clean") { model.markSafe(includeRedownload: true) }
                        Divider()
                        Button("Clear all") { model.unmarkAll() }
                    }
                    .fixedSize()
                }
            }
        }
    }
}

struct GroupCard: View {
    @EnvironmentObject var model: AppModel
    var group: RecipeGroup
    var body: some View {
        let items = model.items(in: group)
        Button { model.route = .group(group) } label: {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        GroupGlyph(group: group, size: 34)
                        Spacer()
                        Text(bytes(model.total(group))).font(.title3.weight(.bold)).monospacedDigit()
                    }
                    Text(group.title).font(.headline)
                    Text(group.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                    SafetyBar(parts: SafetyLevel.allCases.map { l in (l, items.filter { $0.safety == l }.reduce(0) { $0 + $1.sizeBytes }) })
                    Text("\(items.count) items · \(items.filter { model.marked.contains($0.id) }.count) marked")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct SafetyLegendCard: View {
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("What the labels mean").font(.headline)
                Text("Labels tell you what happens if you clean it. Only Safe items are marked to clean at first.")
                    .font(.callout).foregroundStyle(.secondary)
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                    ForEach(SafetyLevel.allCases) { l in
                        GridRow {
                            SafetyBadge(level: l)
                            Text(l.meaning).font(.callout)
                        }
                    }
                }
            }
        }
    }
}
