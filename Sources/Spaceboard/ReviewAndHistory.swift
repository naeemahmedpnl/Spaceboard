import SwiftUI
import SpaceboardCore

struct ReviewSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmPermanent = false

    var body: some View {
        VStack(spacing: 0) {
            if let result = model.lastResult, !model.cleaning {
                ResultView(result: result) { model.lastResult = nil; dismiss() }
            } else {
                review
            }
        }
        .frame(width: 640, height: 560)
    }

    private var review: some View {
        let items = model.markedItems.sorted { ($0.safety, -$0.sizeBytes) < ($1.safety, -$1.sizeBytes) }
        let running = model.runningApps(for: items)
        let permanent = items.filter(\.method.isPermanent)
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Review before cleaning").font(.title2.weight(.bold))
                Text("Files go to the Trash, and History can put them back. Space is freed once you empty the Trash.")
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            if !running.isEmpty {
                Label("\(running.joined(separator: ", ")) \(running.count == 1 ? "is" : "are") open. Quit them first so they don't recreate or lock these files mid-clean.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange).padding(.horizontal, 20).padding(.bottom, 10)
            }
            if !permanent.isEmpty {
                Label("\(permanent.count) simulator item(s) are removed with Xcode's own tool. This can't be undone.",
                      systemImage: "exclamationmark.octagon")
                    .font(.callout).foregroundStyle(.red).padding(.horizontal, 20).padding(.bottom, 10)
            }
            List {
                ForEach(SafetyLevel.allCases) { level in
                    let list = items.filter { $0.safety == level }
                    if !list.isEmpty {
                        Section {
                            ForEach(list) { item in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title).lineLimit(1)
                                        Text(item.recipeTitle).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(bytes(item.sizeBytes)).monospacedDigit()
                                    Button { model.toggle(item) } label: { Image(systemName: "minus.circle") }
                                        .buttonStyle(.borderless).help("Don't clean this")
                                }
                            }
                        } header: {
                            HStack { SafetyBadge(level: level); Spacer(); Text(bytes(list.reduce(0) { $0 + $1.sizeBytes })).monospacedDigit() }
                        }
                    }
                }
            }
            Divider()
            HStack {
                VStack(alignment: .leading) {
                    Text("\(items.count) items").font(.caption).foregroundStyle(.secondary)
                    Text(bytes(model.markedTotal)).font(.title3.weight(.bold)).monospacedDigit()
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                if model.cleaning {
                    ProgressView().controlSize(.small).padding(.horizontal)
                } else {
                    Button("Move to Trash") {
                        if permanent.isEmpty { model.clean(items) } else { confirmPermanent = true }
                    }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(items.isEmpty)
                }
            }
            .padding(16)
        }
        .confirmationDialog("Some items can't be undone", isPresented: $confirmPermanent) {
            Button("Clean \(items.count) items", role: .destructive) { model.clean(items) }
        } message: {
            Text("Simulators and runtimes are removed with Xcode's own tool, not moved to the Trash. Everything else goes to the Trash.")
        }
    }
}

struct ResultView: View {
    @EnvironmentObject var model: AppModel
    var result: CleanupResult
    var done: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: result.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 44)).foregroundStyle(result.failures.isEmpty ? .green : .orange)
            Text(bytes(result.freedBytes)).font(.system(size: 34, weight: .bold, design: .rounded))
            if result.trashedCount > 0 {
                Text("\(result.trashedCount) items moved to the Trash. Empty it to free the space.").foregroundStyle(.secondary)
            }
            if result.permanentCount > 0 {
                Text("Removed permanently: \(result.permanentCount) simulator items.").foregroundStyle(.secondary)
            }
            if !result.failures.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Some items couldn't be changed").font(.headline)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(result.failures) { f in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(f.title).font(.callout.weight(.medium))
                                    Text(f.message).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 160)
                }
                .padding(12)
                .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            }
            Spacer()
            HStack {
                Button("Open Trash") { model.openTrash() }
                Spacer()
                Button("Done", action: done).buttonStyle(.borderedProminent).tint(Theme.accent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
    }
}

struct HistoryView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(eyebrow: "History", title: "Everything you cleaned",
                       subtitle: "Everything you clean shows up here, with a way to undo it.")
                .padding(24)
            Divider()
            if model.history.isEmpty {
                EmptyState(symbol: "clock.arrow.circlepath", title: "Nothing cleaned yet",
                           message: "Files go to the Trash, and History can put them back.")
                Spacer()
            } else {
                List(model.history) { r in
                    HStack(spacing: 12) {
                        Image(systemName: r.permanent ? "xmark.bin" : r.restoredAt != nil ? "arrow.uturn.backward.circle" : "trash")
                            .foregroundStyle(r.restoredAt != nil ? .green : .secondary).frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.title).lineLimit(1)
                            Text("\(r.recipeTitle) · \(r.date.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                            Text(status(r)).font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(bytes(r.sizeBytes)).monospacedDigit()
                        if r.canUndo {
                            Button("Undo") { model.undo(r) }
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .background(Theme.canvas)
        .navigationTitle("History")
    }

    private func status(_ r: CleanupRecord) -> String {
        if let d = r.restoredAt { return "Put back \(relativeDate(d))" }
        if r.permanent { return "Removed with Xcode's own tool. This can't be undone." }
        return "Moved to the Trash. You can undo this from History."
    }
}
