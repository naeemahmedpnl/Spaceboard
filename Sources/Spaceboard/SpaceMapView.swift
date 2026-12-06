import SwiftUI
import SpaceboardCore

struct SpaceMapView: View {
    @EnvironmentObject var model: AppModel
    @State private var current: SpaceNode?
    @State private var selected: SpaceNode?

    var body: some View {
        Group {
            if let root = model.spaceMap {
                let node = current ?? root
                VStack(spacing: 0) {
                    Breadcrumb(node: node) { current = $0; selected = nil }
                        .padding(.horizontal, 20).padding(.vertical, 10)
                    Divider()
                    HStack(spacing: 0) {
                        TreemapView(node: node, selected: selected,
                                    onSelect: { selected = $0 },
                                    onOpen: { n in if n.isFolder && !n.children.isEmpty { current = n; selected = nil } })
                            .padding(12)
                        Divider()
                        MapSidePanel(node: selected ?? node) { n in
                            if n.isFolder && !n.children.isEmpty { current = n; selected = nil } else { selected = n }
                        }
                        .frame(width: 300)
                    }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        PageHeader(eyebrow: "Space Map", title: "Every folder in your home",
                                   subtitle: "The Space Map measures every folder in your home and shows it as tiles: the bigger the tile, the more space it takes. Mapping only reads; it never changes anything.")
                        Card {
                            if model.mapping {
                                HStack(spacing: 12) {
                                    ProgressView()
                                    VStack(alignment: .leading) {
                                        Text("Mapping your home folder").font(.headline)
                                        Text("Reading every folder in your home. Large homes take a minute or two.")
                                            .font(.callout).foregroundStyle(.secondary)
                                        Text(model.mapPhase).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            } else {
                                VStack(alignment: .leading, spacing: 10) {
                                    Button { model.mapHome() } label: { Label("Map My Home Folder", systemImage: "square.grid.3x3.square") }
                                        .buttonStyle(.borderedProminent).tint(Theme.accent).controlSize(.large)
                                    Text("Outside your home folder: macOS, apps in /Applications, other users and system snapshots. Spaceboard maps your home folder only.")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .padding(28)
                }
            }
        }
        .background(Theme.canvas)
        .navigationTitle("Space Map")
        .toolbar {
            if model.spaceMap != nil {
                Button { current = nil; selected = nil; model.mapHome() } label: { Label("Map Again", systemImage: "arrow.clockwise") }
                    .disabled(model.mapping)
            }
        }
        .onChange(of: model.spaceMap?.id) { _, _ in current = nil; selected = nil }
    }
}

struct Breadcrumb: View {
    var node: SpaceNode
    var onPick: (SpaceNode) -> Void
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(node.path.enumerated()), id: \.element.id) { i, n in
                if i > 0 { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary) }
                Button(n.name) { onPick(n) }.buttonStyle(.link).lineLimit(1)
            }
            Spacer()
            Text(bytes(node.size)).font(.callout.weight(.semibold)).monospacedDigit()
        }
    }
}

struct TreemapView: View {
    var node: SpaceNode
    var selected: SpaceNode?
    var onSelect: (SpaceNode) -> Void
    var onOpen: (SpaceNode) -> Void

    var body: some View {
        GeometryReader { g in
            let kids = node.children.filter { $0.size > 0 }
            let rects = TreemapLayout.layout(kids.map { Double($0.size) },
                                             in: .init(x: 0, y: 0, w: Double(g.size.width), h: Double(g.size.height)))
            ZStack(alignment: .topLeading) {
                ForEach(Array(kids.enumerated()), id: \.element.id) { i, k in
                    let r = rects[i]
                    Tile(node: k, color: color(for: k, index: i), selected: selected?.id == k.id,
                         size: CGSize(width: r.w, height: r.h))
                        .frame(width: max(r.w - 3, 0), height: max(r.h - 3, 0))
                        .offset(x: r.x, y: r.y)
                        .onTapGesture(count: 2) { onOpen(k) }
                        .onTapGesture { onSelect(k) }
                        .help("\(k.name) — \(bytes(k.size))")
                }
            }
        }
    }

    private func color(for n: SpaceNode, index: Int) -> Color {
        if n.smallItemsCount > 0 { return .gray.opacity(0.35) }
        return Theme.tilePalette[index % Theme.tilePalette.count]
    }
}

struct Tile: View {
    var node: SpaceNode
    var color: Color
    var selected: Bool
    var size: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(color.gradient.opacity(node.isFolder ? 0.9 : 0.65))
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(selected ? Color.white : .clear, lineWidth: 2.5)
            if size.width > 70 && size.height > 34 {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        if node.isFolder { Image(systemName: "folder.fill").font(.caption2) }
                        Text(node.name).font(.caption.weight(.semibold)).lineLimit(1)
                    }
                    Text(bytes(node.size)).font(.caption2).monospacedDigit().opacity(0.85)
                }
                .foregroundStyle(.white)
                .padding(6)
            }
        }
        .contentShape(Rectangle())
    }
}

struct MapSidePanel: View {
    @EnvironmentObject var model: AppModel
    var node: SpaceNode
    var onPick: (SpaceNode) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(node.name).font(.headline).lineLimit(2)
                Text(bytes(node.size)).font(.title3.weight(.semibold)).monospacedDigit()
                Text(kindText).font(.caption).foregroundStyle(.secondary)
            }
            if let path = node.url?.path, model.items.contains(where: { $0.urls.contains { $0.path.hasPrefix(path) } }) {
                Label("Spaceboard found things to clean in here", systemImage: "sparkles")
                    .font(.caption).foregroundStyle(Theme.accent)
            }
            if let u = node.url {
                Button("Show in Finder") { model.reveal([u]) }.controlSize(.small)
            }
            Divider()
            if !node.children.isEmpty {
                List(node.children) { c in
                    HStack {
                        Image(systemName: c.isFolder ? "folder" : c.isPackage ? "app" : "doc").foregroundStyle(.secondary)
                        Text(c.name).lineLimit(1)
                        Spacer()
                        Text(bytes(c.size)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { onPick(c) }
                }
                .listStyle(.plain)
            } else {
                Spacer()
            }
        }
        .padding(16)
    }

    private var kindText: String {
        if node.smallItemsCount > 0 { return "\(node.smallItemsCount) items too small to show on their own." }
        if node.isPackage { return "An app or library that macOS shows as one file." }
        if node.isFolder { return "Folder. Double-click its tile to look inside." }
        return "File"
    }
}
