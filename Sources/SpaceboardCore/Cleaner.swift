import Foundation

/// One cleanup, kept in History so it can be undone.
public struct CleanupRecord: Codable, Identifiable, Sendable, Hashable {
    public var id: UUID
    public var date: Date
    public var title: String
    public var recipeTitle: String
    public var sizeBytes: Int64
    /// Original location → where it went in the Trash.
    public var entries: [Entry]
    /// Removed with Xcode's tool rather than the Trash.
    public var permanent: Bool
    public var restoredAt: Date?

    public struct Entry: Codable, Sendable, Hashable {
        public var original: String
        public var trashed: String?
    }

    public var canUndo: Bool { !permanent && restoredAt == nil && entries.contains { $0.trashed != nil } }
}

public struct CleanupFailure: Sendable, Identifiable {
    public var id: String { itemID + path }
    public var itemID: String
    public var title: String
    public var path: String
    public var message: String
}

public struct CleanupResult: Sendable {
    public var records: [CleanupRecord] = []
    public var failures: [CleanupFailure] = []
    public var freedBytes: Int64 { records.reduce(0) { $0 + $1.sizeBytes } }
    public var trashedCount: Int { records.filter { !$0.permanent }.count }
    public var permanentCount: Int { records.filter(\.permanent).count }
}

public enum CleanerError: LocalizedError {
    case alreadyExists(String)
    case notInTrash(String)

    public var errorDescription: String? {
        switch self {
        case .alreadyExists(let p): return "\(p) already exists again"
        case .notInTrash(let p): return "\(p) is no longer in the Trash"
        }
    }
}

public enum Cleaner {
    /// Moves items to the Trash (or removes simulators with simctl). Never empties the Trash.
    public static func clean(_ items: [CleanItem]) -> CleanupResult {
        var result = CleanupResult()
        let fm = FileManager.default
        for item in items where item.isCleanable {
            switch item.method {
            case .manual:
                continue
            case .simctlDeleteDevice(let udid):
                let out = Shell.run("/usr/bin/xcrun", ["simctl", "delete", udid], timeout: 120)
                if out.status == 0 {
                    result.records.append(record(item, entries: [], permanent: true))
                } else {
                    result.failures.append(CleanupFailure(itemID: item.id, title: item.title, path: udid, message: out.stderr.trimmed))
                }
            case .simctlDeleteRuntime(let identifier):
                let out = Shell.run("/usr/bin/xcrun", ["simctl", "runtime", "delete", identifier], timeout: 300)
                if out.status == 0 {
                    result.records.append(record(item, entries: [], permanent: true))
                } else {
                    result.failures.append(CleanupFailure(itemID: item.id, title: item.title, path: identifier, message: out.stderr.trimmed))
                }
            case .trash:
                var entries: [CleanupRecord.Entry] = []
                for url in item.urls where fm.fileExists(atPath: url.path) {
                    var resulting: NSURL?
                    do {
                        try fm.trashItem(at: url, resultingItemURL: &resulting)
                        entries.append(.init(original: url.path, trashed: (resulting as URL?)?.path))
                    } catch {
                        result.failures.append(CleanupFailure(itemID: item.id, title: item.title, path: url.path,
                                                              message: error.localizedDescription))
                    }
                }
                if !entries.isEmpty { result.records.append(record(item, entries: entries, permanent: false)) }
            }
        }
        return result
    }

    private static func record(_ item: CleanItem, entries: [CleanupRecord.Entry], permanent: Bool) -> CleanupRecord {
        CleanupRecord(id: UUID(), date: Date(), title: item.title, recipeTitle: item.recipeTitle,
                      sizeBytes: item.sizeBytes, entries: entries, permanent: permanent, restoredAt: nil)
    }

    /// Puts everything from a record back where it was.
    public static func undo(_ record: CleanupRecord) throws -> CleanupRecord {
        let fm = FileManager.default
        for e in record.entries {
            guard let trashed = e.trashed else { continue }
            guard fm.fileExists(atPath: trashed) else { throw CleanerError.notInTrash((e.original as NSString).lastPathComponent) }
            guard !fm.fileExists(atPath: e.original) else { throw CleanerError.alreadyExists(e.original) }
            try fm.createDirectory(at: URL(fileURLWithPath: e.original).deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(atPath: trashed, toPath: e.original)
        }
        var r = record
        r.restoredAt = Date()
        return r
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
