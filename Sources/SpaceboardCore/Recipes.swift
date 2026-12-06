import Foundation

/// Everything a recipe needs to decide what to suggest.
public final class ScanContext: @unchecked Sendable {
    public let home: URL
    public let usage: ProjectUsage
    public let now: Date

    public init(home: URL, usage: ProjectUsage, now: Date = Date()) {
        self.home = home
        self.usage = usage
        self.now = now
    }

    public func url(_ rel: String) -> URL { home.appendingPathComponent(rel) }
    public func glob(_ pattern: String) -> [URL] { Glob.expand(pattern, in: home) }
    public func exists(_ rel: String) -> Bool { FileInfoReader.exists(url(rel)) }
}

/// A recipe knows one kind of leftover and how to label it.
public protocol Recipe: Sendable {
    var id: String { get }
    var title: String { get }
    var group: RecipeGroup { get }
    var summary: String { get }
    func scan(_ ctx: ScanContext) -> [CleanItem]
}

// MARK: - Path based recipes

/// One folder (or glob) that becomes one item.
public struct PathSpec: Sendable {
    public var title: String
    public var patterns: [String]
    public var subtitle: String
    public var appBundleIDs: [String]
    /// Names left out after expanding, e.g. folders another item already covers.
    public var exclude: Set<String>

    public init(_ title: String, _ patterns: [String], subtitle: String = "", apps: [String] = [], exclude: Set<String> = []) {
        self.title = title
        self.patterns = patterns
        self.subtitle = subtitle
        self.appBundleIDs = apps
        self.exclude = exclude
    }
}

/// A recipe made of fixed locations with the same label.
public struct PathRecipe: Recipe {
    public let id: String
    public let title: String
    public let group: RecipeGroup
    public let summary: String
    public let safety: SafetyLevel
    public let whenCleaned: String
    public let specs: [PathSpec]
    public var method: CleanupMethod = .trash
    public var minimumBytes: Int64 = 1_000_000

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        specs.compactMap { spec in
            let urls = spec.patterns.flatMap { ctx.glob($0) }.filter { !spec.exclude.contains($0.lastPathComponent) }
            guard !urls.isEmpty else { return nil }
            let size = Sizer.size(of: urls)
            guard size >= minimumBytes else { return nil }
            let subtitle = spec.subtitle.isEmpty
                ? (urls.count == 1 ? Self.tilde(urls[0], ctx) : "\(urls.count) folders")
                : spec.subtitle
            return CleanItem(recipe: self, key: spec.title, title: spec.title, subtitle: subtitle, urls: urls,
                             sizeBytes: size, safety: safety, explanation: summary, whenCleaned: whenCleaned,
                             method: method, lastUsed: urls.compactMap(FileInfoReader.modified).max(),
                             appBundleIDs: spec.appBundleIDs)
        }
    }

    static func tilde(_ url: URL, _ ctx: ScanContext) -> String {
        url.path.replacingOccurrences(of: ctx.home.path, with: "~")
    }
}

// MARK: - Browsers

struct Browser: Sendable {
    let name: String
    let support: String      // under ~/Library/Application Support
    let caches: String       // under ~/Library/Caches
    let bundleID: String
}

let chromiumBrowsers: [Browser] = [
    Browser(name: "Chrome", support: "Google/Chrome", caches: "Google/Chrome", bundleID: "com.google.Chrome"),
    Browser(name: "Brave", support: "BraveSoftware/Brave-Browser", caches: "BraveSoftware/Brave-Browser", bundleID: "com.brave.Browser"),
    Browser(name: "Edge", support: "Microsoft Edge", caches: "Microsoft Edge", bundleID: "com.microsoft.edgemac"),
    Browser(name: "Arc", support: "Arc/User Data", caches: "Arc", bundleID: "company.thebrowser.Browser"),
    Browser(name: "Vivaldi", support: "Vivaldi", caches: "Vivaldi", bundleID: "com.vivaldi.Vivaldi"),
    Browser(name: "Chromium", support: "Chromium", caches: "Chromium", bundleID: "org.chromium.Chromium"),
]

public struct BrowserCachesRecipe: Recipe {
    public let id = "browser-caches"
    public let title = "Browser caches"
    public let group = RecipeGroup.apps
    public let summary = "Browsers keep images, scripts and offline copies of sites so pages open faster. Passwords, history, bookmarks and logins are stored elsewhere and are not touched."

    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        var items: [CleanItem] = []
        let shaderDirs = ["Code Cache", "GPUCache", "DawnGraphiteCache", "DawnWebGPUCache", "GrShaderCache", "ShaderCache"]
        for b in chromiumBrowsers {
            let support = "Library/Application Support/\(b.support)"
            var cacheURLs = ctx.glob("Library/Caches/\(b.caches)")
            for d in shaderDirs {
                cacheURLs += ctx.glob("\(support)/*/\(d)") + ctx.glob("\(support)/\(d)")
            }
            add(&items, ctx, key: "\(b.name)-cache", title: "\(b.name): website files, scripts and shaders",
                urls: cacheURLs, safety: .safe,
                when: "Sites re-download what they need. You stay logged in; history and passwords are kept.",
                apps: [b.bundleID])

            let offline = ctx.glob("\(support)/*/Service Worker/CacheStorage")
            add(&items, ctx, key: "\(b.name)-offline", title: "\(b.name): offline site data", urls: offline,
                safety: .redownload, explanation: "Files sites saved to work offline.",
                when: "Sites that work offline download these files again. You stay logged in.", apps: [b.bundleID])

            let model = ctx.glob("\(support)/OptGuideOnDeviceModel")
            add(&items, ctx, key: "\(b.name)-ai", title: "\(b.name): built-in AI model", urls: model,
                safety: .redownload, explanation: "Built-in AI model used by browser features.",
                when: "\(b.name) downloads it again if its on-device AI features are turned on.", apps: [b.bundleID])
        }
        add(&items, ctx, key: "firefox-cache", title: "Firefox: website files",
            urls: ctx.glob("Library/Caches/Firefox/Profiles/*"), safety: .safe,
            when: "Sites re-download what they need. History and passwords are kept.", apps: ["org.mozilla.firefox"])
        add(&items, ctx, key: "safari-cache", title: "Safari: website files",
            urls: ctx.glob("Library/Caches/com.apple.Safari"), safety: .safe,
            when: "Safari re-downloads what sites need. History and passwords are kept.", apps: ["com.apple.Safari"])
        return items
    }

    private func add(_ items: inout [CleanItem], _ ctx: ScanContext, key: String, title: String, urls: [URL],
                     safety: SafetyLevel, explanation: String? = nil, when: String, apps: [String]) {
        guard !urls.isEmpty else { return }
        let size = Sizer.size(of: urls)
        guard size >= 5_000_000 else { return }
        items.append(CleanItem(recipe: self, key: key, title: title,
                               subtitle: urls.count == 1 ? PathRecipe.tilde(urls[0], ctx) : "\(urls.count) folders",
                               urls: urls, sizeBytes: size, safety: safety,
                               explanation: explanation ?? summary, whenCleaned: when, appBundleIDs: apps))
    }
}

// MARK: - Code editors

public struct EditorCachesRecipe: Recipe {
    public let id = "editor-caches"
    public let title = "Code editor caches"
    public let group = RecipeGroup.apps
    public let summary = "VS Code-based editors keep compiled code, GPU shaders, extension downloads and logs. Settings, extensions and history are kept."

    public init() {}

    static let editors: [(String, String, String)] = [
        ("VS Code", "Code", "com.microsoft.VSCode"),
        ("Cursor", "Cursor", "com.todesktop.230313mzl4w4u92"),
        ("Windsurf", "Windsurf", "com.exafunction.windsurf"),
        ("Antigravity", "Antigravity", "com.google.antigravity"),
        ("Antigravity IDE", "Antigravity IDE", "com.google.antigravity"),
    ]
    static let parts = ["Cache", "CachedData", "GPUCache", "Code Cache", "CachedExtensionVSIXs",
                        "CachedProfilesData", "logs", "DawnGraphiteCache", "DawnWebGPUCache", "Service Worker/CacheStorage"]

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        Self.editors.compactMap { name, folder, bundle in
            let base = "Library/Application Support/\(folder)"
            let urls = Self.parts.flatMap { ctx.glob("\(base)/\($0)") }
            let size = Sizer.size(of: urls)
            guard size >= 5_000_000 else { return nil }
            return CleanItem(recipe: self, key: folder, title: name, subtitle: "Compiled code, shaders, extension downloads, logs",
                             urls: urls, sizeBytes: size, safety: .safe, explanation: summary,
                             whenCleaned: "\(name) rebuilds these on launch. Settings, extensions and chats are kept.",
                             appBundleIDs: [bundle])
        }
    }
}

// MARK: - Package managers

public enum PackageRecipes {
    public static let caches = PathRecipe(
        id: "package-caches", title: "Package manager caches", group: .packages,
        summary: "Download caches kept by package managers and build tools. Each tool fetches what it needs again.",
        safety: .redownload, whenCleaned: "Installs work the same; packages are downloaded again on the next install.",
        specs: [
            PathSpec("pip cache", ["Library/Caches/pip"], subtitle: "Downloaded Python wheels. pip downloads them again on the next install."),
            PathSpec("Homebrew downloads", ["Library/Caches/Homebrew"], subtitle: "Installers for formulae that are already installed. Installed tools keep working."),
            PathSpec("CocoaPods download cache", ["Library/Caches/CocoaPods"], subtitle: "Downloaded pod sources. `pod install` fetches them again."),
            PathSpec("Swift package checkouts", ["Library/Caches/org.swift.swiftpm"], subtitle: "Xcode fetches them again on the next package resolve."),
            PathSpec("Playwright browsers", ["Library/Caches/ms-playwright"], subtitle: "Test browsers. `npx playwright install` downloads them again."),
            PathSpec("Playwright browsers (Go)", ["Library/Caches/ms-playwright-go"], subtitle: "Test browsers for playwright-go. Downloaded again on next use."),
            PathSpec("Cargo registry cache", [".cargo/registry/cache"], subtitle: "Downloaded crate archives. Cargo downloads them again."),
            PathSpec("Go modules", ["go/pkg/mod"], subtitle: "Downloaded Go modules. `go build` downloads them again."),
            PathSpec("Maven repository", [".m2/repository"], subtitle: "Downloaded Java libraries. Maven downloads them again."),
            PathSpec("Rust toolchain installer cache", ["Library/Caches/puccinialin"], subtitle: "Rust toolchain a Python build downloaded."),
        ])

    public static let node = PathRecipe(
        id: "node-caches", title: "Node package caches", group: .node,
        summary: "npm, Yarn, pnpm and Bun keep a copy of every package they ever downloaded.",
        safety: .redownload, whenCleaned: "Installs work the same; packages are downloaded again on the next install.",
        specs: [
            PathSpec("npm cache", [".npm/_cacache"]),
            PathSpec("Yarn cache", ["Library/Caches/Yarn"]),
            PathSpec("pnpm store", ["Library/pnpm/store"]),
            PathSpec("Bun cache", [".bun/install/cache"]),
            PathSpec("node-gyp headers", ["Library/Caches/node-gyp"], subtitle: "Node headers for native modules. Downloaded again when a module compiles."),
            PathSpec("TypeScript type cache", ["Library/Caches/typescript"], subtitle: "Type definitions the editor fetched automatically."),
        ])
}

// MARK: - System files

public enum SystemRecipes {
    public static let logs = PathRecipe(
        id: "app-logs", title: "App logs", group: .system,
        summary: "Log files apps write while running. They start fresh.",
        safety: .safe, whenCleaned: "Apps start new log files the next time they run.",
        specs: [PathSpec("App logs", ["Library/Logs/*"], subtitle: "~/Library/Logs", exclude: ["CoreSimulator", "DiagnosticReports"]),
                PathSpec("Simulator logs", ["Library/Logs/CoreSimulator"], subtitle: "Logs from iOS simulators.")])

    public static let mail = PathRecipe(
        id: "mail-downloads", title: "Mail attachments opened", group: .system,
        summary: "Copies of attachments you opened. The originals stay in your mail.",
        safety: .safe, whenCleaned: "Mail makes a new copy the next time you open an attachment.",
        specs: [PathSpec("Mail attachments opened", ["Library/Containers/com.apple.mail/Data/Library/Mail Downloads"], apps: ["com.apple.mail"])])

    public static let firmware = PathRecipe(
        id: "ios-updates", title: "iOS software updates", group: .system,
        summary: "Firmware Finder downloaded for an update. Apple serves it again if needed.",
        safety: .redownload, whenCleaned: "Apple serves it again when a device needs it.",
        specs: [PathSpec("iPhone software updates", ["Library/iTunes/iPhone Software Updates"]),
                PathSpec("iPad software updates", ["Library/iTunes/iPad Software Updates"])])

    public static let xcodeDocs = PathRecipe(
        id: "xcode-docs", title: "Xcode documentation cache", group: .system,
        summary: "Offline developer docs. Xcode downloads them again when you open the docs.",
        safety: .redownload, whenCleaned: "Xcode downloads them again when you open the docs.",
        specs: [PathSpec("Xcode documentation cache", ["Library/Developer/Xcode/DocumentationCache"], apps: ["com.apple.dt.Xcode"])])
}

/// Apps that update themselves leave the downloaded update behind.
public struct AppUpdatesRecipe: Recipe {
    public let id = "app-updates"
    public let title = "Old app updates"
    public let group = RecipeGroup.apps
    public let summary = "Apps that update themselves (Sparkle, Squirrel/ShipIt) leave the downloaded update behind after installing it."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        let urls = ctx.glob("Library/Caches/*/org.sparkle-project.Sparkle") + ctx.glob("Library/Caches/*.ShipIt")
        return urls.compactMap { u in
            let size = Sizer.size(of: u)
            guard size >= 5_000_000 else { return nil }
            let owner = u.lastPathComponent.hasSuffix(".ShipIt") ? u.lastPathComponent : u.deletingLastPathComponent().lastPathComponent
            return CleanItem(recipe: self, key: u.path, title: owner.replacingOccurrences(of: ".ShipIt", with: ""),
                             subtitle: PathRecipe.tilde(u, ctx), urls: [u], sizeBytes: size, safety: .safe,
                             explanation: summary, whenCleaned: "An update that was already installed. The app downloads the next one itself.")
        }
    }
}

public struct TrashRecipe: Recipe {
    public let id = "trash"
    public let title = "Trash"
    public let group = RecipeGroup.system
    public let summary = "Files in the Trash still take up space until you empty it. Emptying can't be undone, so Spaceboard leaves that to you."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        let u = ctx.url(".Trash")
        let size = Sizer.size(of: u)
        guard size > 0 else { return [] }
        return [CleanItem(recipe: self, key: "trash", title: "Trash",
                          subtitle: "Everything you moved to the Trash, including Spaceboard cleanups",
                          urls: [u], sizeBytes: size, safety: .manual, explanation: summary,
                          whenCleaned: "Still takes space until emptied. Check nothing you need is in there first.",
                          method: .manual(steps: "Open the Trash in Finder, check its contents, then choose Empty. This can't be undone."))]
    }
}

public struct IPhoneBackupsRecipe: Recipe {
    public let id = "iphone-backups"
    public let title = "iPhone and iPad backups"
    public let group = RecipeGroup.system
    public let summary = "Finder backups of your iPhone or iPad. Each one is a full copy of the device's data. Keep the latest backup of a device you still use, unless it backs up to iCloud."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        struct B { let url: URL; let device: String; let date: Date? }
        let backups: [B] = ctx.glob("Library/Application Support/MobileSync/Backup/*").map { u in
            let info = NSDictionary(contentsOf: u.appendingPathComponent("Info.plist"))
            return B(url: u, device: info?["Device Name"] as? String ?? "Unknown device",
                     date: info?["Last Backup Date"] as? Date ?? FileInfoReader.modified(u))
        }
        let newest = Dictionary(grouping: backups, by: \.device).compactMapValues { list in
            list.max { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }?.url
        }
        return backups.compactMap { b in
            let size = Sizer.size(of: b.url)
            guard size > 0 else { return nil }
            let isNewest = newest[b.device] == b.url
            let date = b.date.map { DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .none) } ?? "unknown date"
            return CleanItem(recipe: self, key: b.url.lastPathComponent, title: "\(b.device) backup",
                             subtitle: "Last backup \(date)", urls: [b.url], sizeBytes: size, safety: .review,
                             explanation: summary, whenCleaned: "The backup is gone. Your device and iCloud are not affected.",
                             reason: isNewest
                                ? "The most recent backup of this device. Keep it unless the device backs up to iCloud."
                                : "An older backup. A newer backup of \(b.device) exists.",
                             lastUsed: b.date)
        }
    }
}

// MARK: - Large files

public struct InstallersRecipe: Recipe {
    public let id = "installers"
    public let title = "Installers"
    public let group = RecipeGroup.large
    public let summary = "Disk images and installer packages you downloaded. Once an app is installed, its installer is just a copy you can download again."
    static let exts: Set<String> = ["dmg", "pkg", "mpkg", "iso", "xip", "msi", "exe", "apk", "aab", "ipsw"]
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        var items: [CleanItem] = []
        for folder in ["Downloads", "Desktop"] {
            let root = ctx.url(folder)
            guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey],
                                                         options: [.skipsPackageDescendants, .skipsHiddenFiles]) else { continue }
            for case let u as URL in e {
                if e.level > 3 { e.skipDescendants(); continue }
                guard Self.exts.contains(u.pathExtension.lowercased()) else { continue }
                let size = Sizer.size(of: u)
                guard size >= 10_000_000 else { continue }
                items.append(CleanItem(recipe: self, key: u.path, title: u.lastPathComponent,
                                       subtitle: PathRecipe.tilde(u.deletingLastPathComponent(), ctx), urls: [u],
                                       sizeBytes: size, safety: .redownload, explanation: summary,
                                       whenCleaned: "An installer. If the app is installed, you can download this again any time.",
                                       lastUsed: FileInfoReader.lastUsed(u)))
            }
        }
        return items
    }
}

public struct LargeOldFilesRecipe: Recipe {
    public let id = "large-old-files"
    public let title = "Large files you haven't opened"
    public let group = RecipeGroup.large
    public let summary = "Files over 500 MB in Downloads, Desktop, Documents and Movies that you haven't opened or changed in 3 months."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        let cutoff = ctx.now.addingTimeInterval(-90 * 86_400)
        var items: [CleanItem] = []
        for folder in ["Downloads", "Desktop", "Documents", "Movies"] {
            let root = ctx.url(folder)
            guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                                                         options: [.skipsPackageDescendants, .skipsHiddenFiles]) else { continue }
            for case let u as URL in e {
                if UsageParsers.skipDirs.contains(u.lastPathComponent) { e.skipDescendants(); continue }
                guard let v = try? u.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), v.isRegularFile == true,
                      (v.fileSize ?? 0) >= 500_000_000 else { continue }
                if InstallersRecipe.exts.contains(u.pathExtension.lowercased()) { continue } // listed as installers
                guard let used = FileInfoReader.lastUsed(u), used < cutoff else { continue }
                let date = DateFormatter.localizedString(from: used, dateStyle: .medium, timeStyle: .none)
                items.append(CleanItem(recipe: self, key: u.path, title: u.lastPathComponent,
                                       subtitle: PathRecipe.tilde(u.deletingLastPathComponent(), ctx), urls: [u],
                                       sizeBytes: Sizer.size(of: u), safety: .review, explanation: summary,
                                       whenCleaned: "Moves to the Trash. History can put it back until you empty the Trash.",
                                       reason: "Not opened or changed since \(date). Only you know if you still need it.",
                                       lastUsed: used))
            }
        }
        return items
    }
}

// MARK: - Clean in their own app

public enum OwnAppRecipes {
    public static let docker = PathRecipe(
        id: "docker", title: "Docker virtual disk", group: .packages,
        summary: "Docker Desktop keeps every image, container and volume inside one virtual disk. Removing files from it by hand would corrupt it, so clean it from Docker itself.",
        safety: .manual, whenCleaned: "Holds your images and volumes. Clean unused ones from Docker.",
        specs: [PathSpec("Docker virtual disk", ["Library/Containers/com.docker.docker/Data/vms"],
                         subtitle: "Images, containers, volumes and build cache")],
        method: .manual(steps: "Run `docker system prune -a` in Terminal, or open Docker Desktop › Settings › Resources and reduce the disk."))

    public static let chats = PathRecipe(
        id: "chat-media", title: "Chat media", group: .apps,
        summary: "Photos, videos and files received in chats. Deleting them from Finder would break the app's database, so clean them from the app's own storage screen.",
        safety: .manual, whenCleaned: "Your chat media. Only you can decide which chats to clear.",
        specs: [
            PathSpec("WhatsApp media", ["Library/Group Containers/group.net.whatsapp.WhatsApp.shared/Message/Media"],
                     subtitle: "Photos, videos and documents from chats"),
            PathSpec("Telegram media", ["Library/Group Containers/6N38VWS5BX.ru.keepcoder.Telegram",
                                        "Library/Group Containers/6N38VWS5BX.org.telegram.desktop"],
                     subtitle: "Photos, videos and documents from chats"),
        ],
        method: .manual(steps: "WhatsApp: Settings › Storage and Data › Manage Storage. Start with large files and forwarded media.\nTelegram: Settings › Data and Storage › Storage Usage › Clear."))
}
