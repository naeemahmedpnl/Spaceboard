import Foundation

/// One tile on the Space Map.
public final class SpaceNode: Identifiable, @unchecked Sendable {
    public let id = UUID()
    public let name: String
    public let url: URL?
    public let size: Int64
    public let isFolder: Bool
    public let isPackage: Bool
    /// "N items too small to show on their own."
    public let smallItemsCount: Int
    public private(set) var children: [SpaceNode]
    public weak var parent: SpaceNode?

    init(name: String, url: URL?, size: Int64, isFolder: Bool, isPackage: Bool, children: [SpaceNode] = [], smallItemsCount: Int = 0) {
        self.name = name
        self.url = url
        self.size = size
        self.isFolder = isFolder
        self.isPackage = isPackage
        self.children = children
        self.smallItemsCount = smallItemsCount
        for c in children { c.parent = self }
    }

    public var path: [SpaceNode] {
        var p: [SpaceNode] = [self]
        var n = parent
        while let x = n { p.insert(x, at: 0); n = x.parent }
        return p
    }
}

/// Measures every folder in the home folder. Mapping only reads; it never changes anything.
public enum SpaceMapper {
    /// How deep tiles are kept. Deeper folders are still measured.
    static let keepDepth = 5
    static let maxChildren = 60

    public static func map(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                           progress: (@Sendable (String) -> Void)? = nil) -> SpaceNode {
        let top = FileInfoReader.children(home)
        var nodes = [SpaceNode?](repeating: nil, count: top.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: top.count) { i in
            progress?(top[i].lastPathComponent)
            let n = measure(top[i], depth: 1)
            lock.lock(); nodes[i] = n; lock.unlock()
        }
        return folderNode(name: "Home", url: home, children: nodes.compactMap { $0 })
    }

    static let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey,
                                            .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]

    static func measure(_ url: URL, depth: Int) -> SpaceNode? {
        guard let v = try? url.resourceValues(forKeys: keys), v.isSymbolicLink != true else { return nil }
        let name = url.lastPathComponent
        if v.isDirectory == true {
            if v.isPackage == true {
                return SpaceNode(name: name, url: url, size: Sizer.size(of: url), isFolder: false, isPackage: true)
            }
            if depth > keepDepth {
                return SpaceNode(name: name, url: url, size: Sizer.size(of: url), isFolder: true, isPackage: false)
            }
            let kids = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys))) ?? []
            return folderNode(name: name, url: url, children: kids.compactMap { measure($0, depth: depth + 1) })
        }
        let size = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        return SpaceNode(name: name, url: url, size: size, isFolder: false, isPackage: false)
    }

    static func folderNode(name: String, url: URL, children: [SpaceNode]) -> SpaceNode {
        let total = children.reduce(0) { $0 + $1.size }
        let sorted = children.sorted { $0.size > $1.size }
        let minSize = max(Int64(Double(total) * 0.002), 1)
        var kept = Array(sorted.prefix(maxChildren).filter { $0.size >= minSize })
        let rest = sorted.dropFirst(kept.count)
        let restSize = rest.reduce(0) { $0 + $1.size }
        if restSize > 0 {
            kept.append(SpaceNode(name: "\(rest.count) small items", url: nil, size: restSize, isFolder: false,
                                  isPackage: false, smallItemsCount: rest.count))
        }
        return SpaceNode(name: name, url: url, size: total, isFolder: true, isPackage: false, children: kept)
    }
}

/// Squarified treemap layout.
public enum TreemapLayout {
    public struct Rect: Sendable, Equatable {
        public var x, y, w, h: Double
        public init(x: Double, y: Double, w: Double, h: Double) { self.x = x; self.y = y; self.w = w; self.h = h }
    }

    public static func layout(_ sizes: [Double], in rect: Rect) -> [Rect] {
        var result = [Rect](repeating: Rect(x: 0, y: 0, w: 0, h: 0), count: sizes.count)
        let total = sizes.reduce(0, +)
        guard total > 0, rect.w > 0, rect.h > 0 else { return result }
        let scale = rect.w * rect.h / total
        let areas = sizes.map { $0 * scale }
        var indices = Array(areas.indices)
        var r = rect

        func worst(_ row: [Int], _ side: Double) -> Double {
            let s = row.reduce(0) { $0 + areas[$1] }
            guard s > 0 else { return .infinity }
            let mx = row.map { areas[$0] }.max()!, mn = row.map { areas[$0] }.min()!
            return max(side * side * mx / (s * s), (s * s) / (side * side * max(mn, 0.0001)))
        }

        while !indices.isEmpty {
            let side = min(r.w, r.h)
            var row: [Int] = [indices.removeFirst()]
            while let next = indices.first, worst(row + [next], side) <= worst(row, side) {
                row.append(indices.removeFirst())
            }
            let rowArea = row.reduce(0) { $0 + areas[$1] }
            if r.w >= r.h {
                let colW = rowArea / max(r.h, 0.0001)
                var y = r.y
                for i in row {
                    let h = areas[i] / max(colW, 0.0001)
                    result[i] = Rect(x: r.x, y: y, w: colW, h: h)
                    y += h
                }
                r = Rect(x: r.x + colW, y: r.y, w: max(r.w - colW, 0), h: r.h)
            } else {
                let rowH = rowArea / max(r.w, 0.0001)
                var x = r.x
                for i in row {
                    let w = areas[i] / max(rowH, 0.0001)
                    result[i] = Rect(x: x, y: r.y, w: w, h: rowH)
                    x += w
                }
                r = Rect(x: r.x, y: r.y + rowH, w: r.w, h: max(r.h - rowH, 0))
            }
        }
        return result
    }
}
