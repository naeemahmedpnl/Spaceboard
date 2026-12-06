import SwiftUI
import SpaceboardCore

struct DuplicatesView: View {
    @EnvironmentObject var model: AppModel
    /// Copies the user chose to move to the Trash.
    @State private var chosen: Set<String> = []
    @State private var initialized = false

    var body: some View {
        let sets = model.duplicates ?? []
        let keepers = Dictionary(uniqueKeysWithValues: sets.compactMap { s in model.keepStrategy.keeper(in: s).map { (s.id, $0) } })
        let toTrash = sets.flatMap(\.files).filter { chosen.contains($0.id) }

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                PageHeader(eyebrow: "Exact Duplicates", title: "Identical files in your personal folders",
                           subtitle: "Files that are byte-for-byte identical to another file in Downloads, Desktop, Documents, Pictures, Movies and Music. Spaceboard always keeps at least one copy of each, and never looks inside code projects or websites, where every file belongs to its project.")
                HStack {
                    if model.findingDuplicates {
                        ProgressView().controlSize(.small)
                        Text("Looking for duplicates…").foregroundStyle(.secondary)
                    } else {
                        Button { model.findDuplicates(); initialized = false } label: {
                            Label(model.duplicates == nil ? "Find Duplicates" : "Look Again", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.borderedProminent).tint(Theme.accent)
                    }
                    Spacer()
                    if !sets.isEmpty {
                        Picker("In every set, keep the", selection: $model.keepStrategy) {
                            ForEach(KeepStrategy.allCases) { Text($0.title).tag($0) }
                        }
                        .fixedSize()
                    }
                }
            }
            .padding(24)
            Divider()

            if model.duplicates == nil {
                EmptyState(symbol: "doc.on.doc", title: "Find files you have twice",
                           message: "Run a scan to compare files in Downloads, Desktop, Documents, Pictures, Movies and Music.")
                Spacer()
            } else if sets.isEmpty {
                EmptyState(symbol: "checkmark.circle", title: "No duplicates",
                           message: "No identical files over 1 MB in your personal folders.")
                Spacer()
            } else {
                List {
                    ForEach(sets) { set in
                        Section {
                            ForEach(set.files) { f in
                                let isKeeper = keepers[set.id]?.id == f.id
                                HStack {
                                    Toggle("", isOn: Binding(get: { chosen.contains(f.id) },
                                                             set: { on in toggle(f, in: set, on: on) }))
                                        .toggleStyle(.checkbox).labelsHidden()
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(f.url.deletingLastPathComponent().path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                                            .font(.callout).lineLimit(1).truncationMode(.middle)
                                        if let m = f.modified {
                                            Text("Changed \(m.formatted(date: .abbreviated, time: .omitted))").font(.caption2).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    if isKeeper { Chip(text: "Suggested copy to keep", symbol: "star.fill", color: Theme.accent) }
                                    Button { model.reveal([f.url]) } label: { Image(systemName: "magnifyingglass") }
                                        .buttonStyle(.borderless).help("Show in Finder")
                                }
                            }
                        } header: {
                            HStack {
                                Text(set.files.first?.url.lastPathComponent ?? "")
                                Spacer()
                                Text("\(set.files.count) × \(bytes(set.size)) · \(bytes(set.extraBytes)) in extra copies").monospacedDigit()
                            }
                        }
                    }
                }
                Divider()
                HStack {
                    Text("\(sets.count) sets of identical files · One copy is always kept").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text(bytes(toTrash.reduce(0) { $0 + $1.size })).font(.headline).monospacedDigit()
                    Button("Move \(toTrash.count) Copies to the Trash") {
                        model.cleanDuplicates(toTrash, keepers: keepers)
                        chosen.subtract(toTrash.map(\.id))
                    }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                    .disabled(toTrash.isEmpty || model.cleaning)
                }
                .padding(14)
            }
        }
        .background(Theme.canvas)
        .navigationTitle("Duplicates")
        .onChange(of: model.duplicates) { _, _ in resetChoices(keepers) }
        .onChange(of: model.keepStrategy) { _, _ in resetChoices(Dictionary(uniqueKeysWithValues: (model.duplicates ?? []).compactMap { s in model.keepStrategy.keeper(in: s).map { (s.id, $0) } })) }
        .onAppear { if !initialized { resetChoices(keepers) } }
    }

    /// Marks every copy except the suggested one.
    private func resetChoices(_ keepers: [String: DuplicateFile]) {
        chosen = Set((model.duplicates ?? []).flatMap { s in s.files.filter { $0.id != keepers[s.id]?.id }.map(\.id) })
        initialized = true
    }

    /// Never lets every copy of a set be chosen.
    private func toggle(_ f: DuplicateFile, in set: DuplicateSet, on: Bool) {
        if on {
            let others = set.files.filter { $0.id != f.id }
            guard others.contains(where: { !chosen.contains($0.id) }) else { NSSound.beep(); return }
            chosen.insert(f.id)
        } else {
            chosen.remove(f.id)
        }
    }
}
