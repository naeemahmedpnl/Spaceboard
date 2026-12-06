import Foundation

public enum ScanEvent: Sendable {
    case phase(String)
    case recipeDone(title: String, found: Int)
}

public struct ScanResult: Sendable {
    public var items: [CleanItem]
    public var usage: ProjectUsage
    public var duration: TimeInterval
    public var date: Date
}

/// Runs every recipe. Scanning never changes anything.
public enum ScanEngine {
    public static let recipes: [any Recipe] = [
        BrowserCachesRecipe(),
        EditorCachesRecipe(),
        DerivedDataRecipe(), ArchivesRecipe(), DeviceSupportRecipe(), SimulatorDevicesRecipe(),
        SimulatorRuntimesRecipe(), SystemRecipes.xcodeDocs,
        GradleDistributionsRecipe(), GradleCachesRecipe(), AndroidSDKRecipe(), OldAndroidStudioRecipe(),
        FlutterRecipe(),
        PackageRecipes.caches, PackageRecipes.node, NodeVersionsRecipe(), CocoaPodsReposRecipe(),
        SystemRecipes.logs, SystemRecipes.mail, SystemRecipes.firmware, AppUpdatesRecipe(),
        IPhoneBackupsRecipe(), TrashRecipe(),
        InstallersRecipe(), LargeOldFilesRecipe(),
        OwnAppRecipes.docker, OwnAppRecipes.chats,
    ]

    /// Folders checked for projects: the home folder's own folders plus any the user added.
    public static func projectRoots(home: URL, extra: [URL]) -> [URL] {
        let skip: Set<String> = ["Library", "Applications", "Movies", "Music", "Pictures", "Public"]
        let base = FileInfoReader.children(home).filter {
            !$0.lastPathComponent.hasPrefix(".") && !skip.contains($0.lastPathComponent) && FileInfoReader.isDirectory($0)
        }
        return base + extra
    }

    public static func run(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                           extraRoots: [URL] = [],
                           progress: (@Sendable (ScanEvent) -> Void)? = nil) -> ScanResult {
        let start = Date()
        progress?(.phase("Reading your projects"))
        let usage = UsageParsers.scan(roots: projectRoots(home: home, extra: extraRoots), home: home)
        let ctx = ScanContext(home: home, usage: usage)

        progress?(.phase("Measuring files"))
        var results = [[CleanItem]](repeating: [], count: recipes.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: recipes.count) { i in
            let found = recipes[i].scan(ctx)
            lock.lock(); results[i] = found; lock.unlock()
            progress?(.recipeDone(title: recipes[i].title, found: found.count))
        }
        // Drop duplicate ids (two globs that met the same folder).
        var seen = Set<String>()
        let items = results.flatMap { $0 }.filter { seen.insert($0.id).inserted }
        return ScanResult(items: items, usage: usage, duration: Date().timeIntervalSince(start), date: Date())
    }
}
