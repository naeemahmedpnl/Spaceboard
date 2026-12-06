import Foundation

/// A part of a browser profile, for the breakdown bar.
public struct ProfilePart: Identifiable, Sendable, Hashable {
    public enum Kind: String, Sendable, CaseIterable {
        case cache, siteData, extensions, history, other
        public var title: String {
            switch self {
            case .cache: return "Cache: website files"
            case .siteData: return "Site storage & logins"
            case .extensions: return "Extensions"
            case .history: return "History"
            case .other: return "Settings and everything else"
            }
        }
        public var detail: String {
            switch self {
            case .cache: return "Images, scripts and shaders. Rebuilt as you browse."
            case .siteData: return "Logins, saved site state and databases. Cleaning would sign you out."
            case .extensions: return "Installed extensions, their settings and web apps."
            case .history: return "Browsing history, tabs and favicons."
            case .other: return "Settings, bookmarks, passwords and everything else."
            }
        }
    }
    public var id: String { kind.rawValue }
    public var kind: Kind
    public var size: Int64
}

public struct BrowserProfile: Identifiable, Sendable, Hashable {
    public var id: String { browser + "/" + folder }
    public var browser: String
    public var name: String
    public var email: String?
    public var folder: String
    public var url: URL
    public var size: Int64
    public var parts: [ProfilePart]
}

/// Reads Chrome, Brave, Edge, Arc, Vivaldi and Firefox profiles. View only.
public enum BrowserProfiles {
    static let partFolders: [ProfilePart.Kind: [String]] = [
        .cache: ["Cache", "Code Cache", "GPUCache", "DawnGraphiteCache", "DawnWebGPUCache", "Service Worker/CacheStorage", "Shared Dictionary"],
        .siteData: ["Local Storage", "Session Storage", "IndexedDB", "Service Worker/Database", "File System", "Cookies", "databases"],
        .extensions: ["Extensions", "Local Extension Settings", "Sync Extension Settings", "Extension State", "Web Applications"],
        .history: ["History", "Favicons", "Top Sites", "Visited Links", "Sessions"],
    ]

    public static func scan(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [BrowserProfile] {
        var out: [BrowserProfile] = []
        for b in chromiumBrowsers {
            let base = home.appendingPathComponent("Library/Application Support/\(b.support)")
            guard FileInfoReader.isDirectory(base) else { continue }
            var info: [String: [String: Any]] = [:]
            if let d = try? Data(contentsOf: base.appendingPathComponent("Local State")),
               let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
               let p = j["profile"] as? [String: Any], let cache = p["info_cache"] as? [String: [String: Any]] {
                info = cache
            }
            let folders = info.isEmpty
                ? FileInfoReader.children(base).map(\.lastPathComponent).filter { $0 == "Default" || $0.hasPrefix("Profile ") }
                : Array(info.keys)
            for folder in folders {
                let dir = base.appendingPathComponent(folder)
                guard FileInfoReader.isDirectory(dir) else { continue }
                let total = Sizer.size(of: dir)
                let cacheDir = home.appendingPathComponent("Library/Caches/\(b.caches)/\(folder)")
                let external = Sizer.size(of: cacheDir)
                var parts: [ProfilePart] = []
                var counted: Int64 = 0
                for kind in [ProfilePart.Kind.cache, .siteData, .extensions, .history] {
                    var s = Sizer.size(of: partFolders[kind]!.map { dir.appendingPathComponent($0) })
                    counted += s
                    if kind == .cache { s += external }
                    parts.append(ProfilePart(kind: kind, size: s))
                }
                parts.append(ProfilePart(kind: .other, size: max(total - counted, 0)))
                let meta = info[folder]
                out.append(BrowserProfile(browser: b.name, name: meta?["name"] as? String ?? folder,
                                          email: (meta?["user_name"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                                          folder: folder, url: dir, size: total + external, parts: parts))
            }
        }
        // Firefox
        let ff = home.appendingPathComponent("Library/Application Support/Firefox")
        if let ini = FileInfoReader.readText(ff.appendingPathComponent("profiles.ini")) {
            var name: String?
            for line in ini.split(separator: "\n").map({ String($0).trimmingCharacters(in: .whitespaces) }) {
                if line.hasPrefix("Name=") { name = String(line.dropFirst(5)) }
                if line.hasPrefix("Path=") {
                    let rel = String(line.dropFirst(5))
                    let dir = rel.hasPrefix("/") ? URL(fileURLWithPath: rel) : ff.appendingPathComponent(rel)
                    guard FileInfoReader.isDirectory(dir) else { continue }
                    let cache = home.appendingPathComponent("Library/Caches/Firefox/Profiles/\(dir.lastPathComponent)")
                    let total = Sizer.size(of: dir), c = Sizer.size(of: cache)
                    let site = Sizer.size(of: dir.appendingPathComponent("storage"))
                    let ext = Sizer.size(of: dir.appendingPathComponent("extensions"))
                    let hist = Sizer.size(of: [dir.appendingPathComponent("places.sqlite"), dir.appendingPathComponent("favicons.sqlite")])
                    out.append(BrowserProfile(browser: "Firefox", name: name ?? dir.lastPathComponent, email: nil,
                                              folder: dir.lastPathComponent, url: dir, size: total + c,
                                              parts: [ProfilePart(kind: .cache, size: c), ProfilePart(kind: .siteData, size: site),
                                                      ProfilePart(kind: .extensions, size: ext), ProfilePart(kind: .history, size: hist),
                                                      ProfilePart(kind: .other, size: max(total - site - ext - hist, 0))]))
                }
            }
        }
        return out.sorted { $0.size > $1.size }
    }
}
