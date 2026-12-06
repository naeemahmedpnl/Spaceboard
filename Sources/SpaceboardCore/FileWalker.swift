import Foundation
import Darwin

/// Measures how much disk space files and folders take.
public enum Sizer {
    static let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey]

    public static func size(of url: URL) -> Int64 {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue { return fileSize(url) }
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys,
                                                     options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in e {
            guard let v = try? f.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        return total
    }

    public static func size(of urls: [URL]) -> Int64 { urls.reduce(0) { $0 + size(of: $1) } }

    public static func fileSize(_ url: URL) -> Int64 {
        let v = try? url.resourceValues(forKeys: Set(keys))
        return Int64(v?.totalFileAllocatedSize ?? v?.fileAllocatedSize ?? 0)
    }
}

public enum FileInfoReader {
    /// The later of last opened and last modified.
    public static func lastUsed(_ url: URL) -> Date? {
        let v = try? url.resourceValues(forKeys: [.contentAccessDateKey, .contentModificationDateKey])
        return [v?.contentAccessDate, v?.contentModificationDate].compactMap { $0 }.max()
    }

    public static func modified(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    public static func isDirectory(_ url: URL) -> Bool {
        var d: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &d) && d.boolValue
    }

    public static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    public static func children(_ url: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [])) ?? []
    }

    public static func readText(_ url: URL, limit: Int = 512_000) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        guard let d = try? h.read(upToCount: limit) else { return nil }
        return String(data: d, encoding: .utf8)
    }
}

/// Expands simple `*` patterns, one path component at a time.
public enum Glob {
    public static func expand(_ pattern: String, in root: URL) -> [URL] {
        var current = [root]
        for comp in pattern.split(separator: "/").map(String.init) {
            var next: [URL] = []
            for base in current {
                if comp.contains("*") || comp.contains("?") {
                    // FNM_PERIOD: `*` doesn't match hidden names like .DS_Store.
                    for child in FileInfoReader.children(base) where fnmatch(comp, child.lastPathComponent, FNM_PERIOD) == 0 {
                        next.append(child)
                    }
                } else {
                    let u = base.appendingPathComponent(comp)
                    if FileManager.default.fileExists(atPath: u.path) { next.append(u) }
                }
            }
            current = next
            if current.isEmpty { break }
        }
        return current
    }
}

/// Runs a command and returns its output.
public enum Shell {
    public struct Output: Sendable { public let status: Int32; public let stdout: String; public let stderr: String }

    @discardableResult
    public static func run(_ launchPath: String, _ args: [String], timeout: TimeInterval = 60) -> Output {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: launchPath)
        p.arguments = args
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { return Output(status: -1, stdout: "", stderr: error.localizedDescription) }
        // Read before waiting so large outputs don't block the pipe.
        var outData = Data(), errData = Data()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async { outData = out.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        group.enter()
        DispatchQueue.global().async { errData = err.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        if group.wait(timeout: .now() + timeout) == .timedOut { p.terminate() }
        p.waitUntilExit()
        return Output(status: p.terminationStatus,
                      stdout: String(data: outData, encoding: .utf8) ?? "",
                      stderr: String(data: errData, encoding: .utf8) ?? "")
    }

    public static var hasXcode: Bool {
        run("/usr/bin/xcrun", ["--find", "simctl"], timeout: 10).status == 0
    }
}

/// Free and total space of the startup disk.
public struct DiskInfo: Sendable, Equatable {
    public var total: Int64
    public var free: Int64
    public var used: Int64 { total - free }
    public var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    public static func current() -> DiskInfo {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        return DiskInfo(total: Int64(v?.volumeTotalCapacity ?? 0),
                        free: v?.volumeAvailableCapacityForImportantUsage ?? 0)
    }
}
