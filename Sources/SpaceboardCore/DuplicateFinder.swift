import Foundation
import CryptoKit

public struct DuplicateFile: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public var url: URL
    public var size: Int64
    public var modified: Date?
    public var depth: Int { url.pathComponents.count }
}

public struct DuplicateSet: Identifiable, Hashable, Sendable {
    public var id: String { hash }
    public var hash: String
    public var size: Int64
    public var files: [DuplicateFile]
    /// Space freed by keeping one copy.
    public var extraBytes: Int64 { size * Int64(max(files.count - 1, 0)) }
}

/// Gives duplicate copies a place in History. It finds nothing on its own; DuplicateFinder does.
public struct DuplicatesRecipe: Recipe {
    public let id = "duplicates"
    public let title = "Exact Duplicates"
    public let group = RecipeGroup.large
    public let summary = "Files that are byte-for-byte identical to another file in your personal folders. Spaceboard always keeps at least one copy of each."
    public init() {}
    public func scan(_ ctx: ScanContext) -> [CleanItem] { [] }

    public func item(for file: DuplicateFile, keeping keeper: DuplicateFile?) -> CleanItem {
        CleanItem(recipe: self, key: file.url.path, title: file.url.lastPathComponent,
                  subtitle: file.url.deletingLastPathComponent().path, urls: [file.url], sizeBytes: file.size,
                  safety: .review, explanation: summary,
                  whenCleaned: "Moved to the Trash. You can undo this from History.",
                  reason: keeper.map { "An identical copy stays at \($0.url.path), which is kept." })
    }
}

public enum KeepStrategy: String, CaseIterable, Identifiable, Sendable {
    case leastNested, oldest, newest
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .leastNested: return "Least nested folder"
        case .oldest: return "Oldest copy"
        case .newest: return "Newest copy"
        }
    }

    public func keeper(in set: DuplicateSet) -> DuplicateFile? {
        switch self {
        case .leastNested: return set.files.min { ($0.depth, $0.url.path) < ($1.depth, $1.url.path) }
        case .oldest: return set.files.min { ($0.modified ?? .distantFuture) < ($1.modified ?? .distantFuture) }
        case .newest: return set.files.max { ($0.modified ?? .distantPast) < ($1.modified ?? .distantPast) }
        }
    }
}

/// Finds files that are byte-for-byte identical in the personal folders. Never looks inside
/// code projects, websites or packages (like the Photos library), where every file belongs to its project.
public enum DuplicateFinder {
    public static let folders = ["Downloads", "Desktop", "Documents", "Pictures", "Movies", "Music"]
    static let projectMarkers: Set<String> = [".git", "package.json", "Podfile", "pubspec.yaml", "build.gradle",
                                              "Package.swift", "Cargo.toml", "go.mod", "index.html", "Gemfile", "Makefile"]

    public static func find(home: URL = FileManager.default.homeDirectoryForCurrentUser, minSize: Int64 = 1_000_000,
                            progress: (@Sendable (String) -> Void)? = nil) -> [DuplicateSet] {
        progress?("Looking for duplicates")
        var bySize: [Int64: [DuplicateFile]] = [:]
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey, .isDirectoryKey]
        for f in folders {
            let root = home.appendingPathComponent(f)
            guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
                                                         options: [.skipsPackageDescendants, .skipsHiddenFiles]) else { continue }
            for case let u as URL in e {
                guard let v = try? u.resourceValues(forKeys: Set(keys)) else { continue }
                if v.isDirectory == true {
                    if UsageParsers.skipDirs.contains(u.lastPathComponent) || isProject(u) { e.skipDescendants() }
                    continue
                }
                guard v.isRegularFile == true, let s = v.fileSize, Int64(s) >= minSize else { continue }
                bySize[Int64(s), default: []].append(DuplicateFile(url: u, size: Int64(s), modified: v.contentModificationDate))
            }
        }
        progress?("Comparing files")
        var sets: [DuplicateSet] = []
        for (size, files) in bySize where files.count > 1 {
            // Quick pass on the first 64 KB, then a full hash for files that still match.
            let byHead = Dictionary(grouping: files) { hash($0.url, limit: 65_536) ?? UUID().uuidString }
            for (_, group) in byHead where group.count > 1 {
                let byFull = Dictionary(grouping: group) { hash($0.url, limit: nil) ?? UUID().uuidString }
                for (h, same) in byFull where same.count > 1 {
                    sets.append(DuplicateSet(hash: h, size: size, files: same.sorted { $0.url.path < $1.url.path }))
                }
            }
        }
        return sets.sorted { $0.extraBytes > $1.extraBytes }
    }

    static func isProject(_ dir: URL) -> Bool {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return false }
        return names.contains { projectMarkers.contains($0) || $0.hasSuffix(".xcodeproj") }
    }

    static func hash(_ url: URL, limit: Int?) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        var read = 0
        while true {
            let chunk = autoreleasepool { try? h.read(upToCount: 1 << 20) }
            guard let c = chunk, !c.isEmpty else { break }
            hasher.update(data: c)
            read += c.count
            if let l = limit, read >= l { break }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
