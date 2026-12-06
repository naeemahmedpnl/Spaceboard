import SwiftUI
import SpaceboardCore

struct GroupView: View {
    @EnvironmentObject var model: AppModel
    var group: RecipeGroup
    @State private var selection: String?

    var body: some View {
        let items = model.items(in: group)
        let sections = Dictionary(grouping: items, by: \.recipeTitle)
            .sorted { $0.value.reduce(0) { $0 + $1.sizeBytes } > $1.value.reduce(0) { $0 + $1.sizeBytes } }

        VStack(spacing: 0) {
            let markedHere = items.filter { model.marked.contains($0.id) }
            HStack(alignment: .center, spacing: 14) {
                GroupGlyph(group: group, size: 50)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.section.rawValue.uppercased()).font(.caption2.weight(.bold)).tracking(1.2).foregroundStyle(group.color)
                    Text(group.title).font(.system(size: 24, weight: .bold, design: .rounded))
                    Text(group.subtitle).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(bytes(markedHere.reduce(0) { $0 + $1.sizeBytes })).font(.title2.weight(.bold)).monospacedDigit()
                    Text(markedHere.isEmpty ? "Nothing marked yet" : "\(markedHere.count) marked to clean of \(bytes(model.total(group)))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Menu {
                    Button("Mark safe items to clean") { model.markSafe(includeRedownload: false, in: group) }
                    Button("Mark safe and re-download items to clean") { model.markSafe(includeRedownload: true, in: group) }
                    Divider()
                    Button("Clear all") { model.unmarkAll(in: group) }
                } label: { Label("Select", systemImage: "checklist") }
                .fixedSize()
                .disabled(items.isEmpty)
            }
            .padding(.horizontal, 24).padding(.vertical, 16)
            Divider()
            if items.isEmpty {
                Spacer()
                EmptyState(symbol: group.symbol,
                           title: "Nothing found",
                           message: model.lastScan == nil ? "Run a scan from the Dashboard." : "Spaceboard found nothing to clean here.")
                Spacer()
            } else {
                List(selection: $selection) {
                    ForEach(sections, id: \.key) { title, list in
                        Section {
                            ForEach(list) { ItemRow(item: $0).tag($0.id) }
                        } header: {
                            HStack {
                                Text(title)
                                Spacer()
                                Text(bytes(list.reduce(0) { $0 + $1.sizeBytes })).monospacedDigit()
                            }
                        }
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: false))
            }
        }
        .navigationTitle("Spaceboard")
        .inspector(isPresented: Binding(get: { selection != nil }, set: { if !$0 { selection = nil } })) {
            if let id = selection, let item = model.items.first(where: { $0.id == id }) {
                ItemInspector(item: item).inspectorColumnWidth(min: 280, ideal: 320, max: 420)
            } else {
                Text("Select an item").foregroundStyle(.secondary)
            }
        }
        .background(Theme.canvas)
        .onChange(of: group) { _, _ in selection = nil }
    }
}

struct ItemRow: View {
    @EnvironmentObject var model: AppModel
    var item: CleanItem

    var body: some View {
        HStack(spacing: 12) {
            Toggle("", isOn: Binding(get: { model.marked.contains(item.id) }, set: { _ in model.toggle(item) }))
                .toggleStyle(.checkbox).labelsHidden()
                .disabled(!model.canMark(item))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title).font(.body.weight(.medium)).lineLimit(1)
                    if item.inUse { Chip(text: "In use", symbol: "checkmark.seal", color: .green) }
                    if model.isKept(item) { Chip(text: "Always kept", symbol: "pin.fill", color: Theme.accent) }
                }
                Text(item.reason ?? item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            SafetyBadge(level: item.safety)
            Text(bytes(item.sizeBytes)).font(.callout.weight(.semibold)).monospacedDigit().frame(width: 80, alignment: .trailing)
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button("Show in Finder") { model.reveal(item.urls) }
            if model.isKept(item) {
                Button("Stop always keeping") { model.stopKeeping(item.id) }
            } else {
                Button("Always keep this") { model.keep(item) }
            }
        }
    }
}

struct ItemInspector: View {
    @EnvironmentObject var model: AppModel
    var item: CleanItem

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    SafetyBadge(level: item.safety)
                    Text(item.title).font(.title2.weight(.bold))
                    Text(bytes(item.sizeBytes)).font(.title3).monospacedDigit().foregroundStyle(.secondary)
                    if let d = item.lastUsed {
                        Text("Last changed \(relativeDate(d))").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let reason = item.reason {
                    InspectorSection(title: "Why this label", text: reason)
                }
                InspectorSection(title: "What it is", text: item.explanation)
                InspectorSection(title: "When you clean it", text: item.whenCleaned)
                if case .manual(let steps) = item.method {
                    InspectorSection(title: "Clean this from its own app", text: steps)
                }
                if item.method.isPermanent {
                    Label("Simulators and runtimes are removed with Xcode's own tool, not moved to the Trash.", systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.orange)
                }
                if !item.urls.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Location").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        ForEach(item.urls.prefix(8), id: \.self) { u in
                            Text(u.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                                .font(.caption.monospaced()).textSelection(.enabled).lineLimit(2)
                        }
                        if item.urls.count > 8 { Text("and \(item.urls.count - 8) more").font(.caption).foregroundStyle(.secondary) }
                        Button("Show in Finder") { model.reveal(item.urls) }.controlSize(.small)
                    }
                }
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    if model.canMark(item) {
                        Toggle("Marked to clean", isOn: Binding(get: { model.marked.contains(item.id) }, set: { _ in model.toggle(item) }))
                    } else if item.inUse {
                        Text("A project or tool on this Mac uses it, so it can't be marked.").font(.callout).foregroundStyle(.secondary)
                    } else if item.method.isManual {
                        Text("Spaceboard only shows this. Clean it from its own app so nothing breaks.").font(.callout).foregroundStyle(.secondary)
                    }
                    if model.isKept(item) {
                        Button("Stop always keeping") { model.stopKeeping(item.id) }
                    } else if item.isCleanable {
                        Button("Always keep this") { model.keep(item) }
                        Text("Never mark this item to clean, even after a rescan.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct InspectorSection: View {
    var title: String
    var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }
}
