import AppKit
import SwiftUI
import SpaceboardCore

@MainActor
final class AppModel: ObservableObject {
    enum Route: Hashable {
        case dashboard, spaceMap, duplicates, profiles, history
        case group(RecipeGroup)
    }

    // Navigation
    @Published var route: Route? = .dashboard
    @Published var showReview = false
    @Published var showOnboarding: Bool

    // Scan
    @Published var items: [CleanItem] = []
    @Published var marked: Set<String> = []
    @Published var scanning = false
    @Published var phase = ""
    @Published var lastScan: Date?
    @Published var lastDuration: TimeInterval = 0
    @Published var usage = ProjectUsage()
    @Published var disk = DiskInfo.current()

    // Cleaning
    @Published var cleaning = false
    @Published var lastResult: CleanupResult?
    @Published var history: [CleanupRecord]
    @Published var keepRules: [KeepRule]
    @Published var undoError: String?

    // Other screens
    @Published var spaceMap: SpaceNode?
    @Published var mapping = false
    @Published var mapPhase = ""
    @Published var duplicates: [DuplicateSet]?
    @Published var findingDuplicates = false
    @Published var keepStrategy: KeepStrategy = .leastNested
    @Published var profiles: [BrowserProfile]?
    @Published var loadingProfiles = false

    // Settings
    @Published var extraFolders: [String] { didSet { foldersStore.save(extraFolders) } }
    @Published var hasFullDiskAccess = AppModel.checkFullDiskAccess()

    private let defaults = UserDefaults.standard
    private let historyStore = JSONStore<[CleanupRecord]>("history")
    private let pinStore = JSONStore<[KeepRule]>("keep-rules")
    private let foldersStore = JSONStore<[String]>("project-folders")
    private var timer: Timer?

    init() {
        history = historyStore.load() ?? []
        keepRules = pinStore.load() ?? []
        extraFolders = foldersStore.load() ?? []
        defaults.register(defaults: ["showMenuBarExtra": true, "menuBarShowsFreeSpace": true])
        showOnboarding = false
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.disk = DiskInfo.current() }
        }
    }

    // MARK: Derived

    func items(in group: RecipeGroup) -> [CleanItem] {
        items.filter { $0.group == group }.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    func total(_ group: RecipeGroup) -> Int64 { items(in: group).reduce(0) { $0 + $1.sizeBytes } }

    var cleanableTotal: Int64 { items.filter(\.isCleanable).reduce(0) { $0 + $1.sizeBytes } }
    var markedItems: [CleanItem] { items.filter { marked.contains($0.id) } }
    var markedTotal: Int64 { markedItems.reduce(0) { $0 + $1.sizeBytes } }

    func total(of level: SafetyLevel) -> Int64 {
        items.filter { $0.safety == level && $0.isCleanable && !isKept($0) }.reduce(0) { $0 + $1.sizeBytes }
    }

    func isKept(_ item: CleanItem) -> Bool { keepRules.contains { $0.itemID == item.id } }
    func canMark(_ item: CleanItem) -> Bool { item.isCleanable && !isKept(item) }

    // MARK: Scan

    func finishOnboarding() {
        defaults.set(true, forKey: "onboarded")
        showOnboarding = false
        hasFullDiskAccess = Self.checkFullDiskAccess()
        if lastScan == nil { scan() }
    }

    var needsOnboarding: Bool { !defaults.bool(forKey: "onboarded") }

    func runSetupAgain() { showOnboarding = true }

    func scan() {
        guard !scanning else { return }
        scanning = true
        phase = "Reading your projects"
        hasFullDiskAccess = Self.checkFullDiskAccess()
        let extra = extraFolders.map { URL(fileURLWithPath: $0) }
        Task.detached(priority: .userInitiated) { [weak self] in
            let result = ScanEngine.run(extraRoots: extra) { event in
                Task { @MainActor in
                    switch event {
                    case .phase(let p): self?.phase = p
                    case .recipeDone(let t, _): self?.phase = "Measuring \(t.lowercased())"
                    }
                }
            }
            await MainActor.run {
                guard let self else { return }
                self.items = result.items
                self.usage = result.usage
                self.lastScan = result.date
                self.lastDuration = result.duration
                // Keep marks that still exist; only Safe items are marked at first.
                let ids = Set(result.items.map(\.id))
                if self.marked.isEmpty {
                    self.marked = Set(result.items.filter { $0.safety == .safe && self.canMark($0) }.map(\.id))
                } else {
                    self.marked = self.marked.intersection(ids)
                }
                self.scanning = false
                self.phase = ""
                self.disk = DiskInfo.current()
            }
        }
    }

    // MARK: Marking

    func toggle(_ item: CleanItem) {
        guard canMark(item) else { return }
        if marked.contains(item.id) { marked.remove(item.id) } else { marked.insert(item.id) }
    }

    func markSafe(includeRedownload: Bool, in group: RecipeGroup? = nil) {
        let levels: Set<SafetyLevel> = includeRedownload ? [.safe, .redownload] : [.safe]
        for i in items where levels.contains(i.safety) && canMark(i) && (group == nil || i.group == group) {
            marked.insert(i.id)
        }
    }

    func unmarkAll(in group: RecipeGroup? = nil) {
        for i in items where group == nil || i.group == group { marked.remove(i.id) }
    }

    func keep(_ item: CleanItem) {
        guard !isKept(item) else { return }
        keepRules.append(KeepRule(itemID: item.id, title: item.title))
        marked.remove(item.id)
        pinStore.save(keepRules)
    }

    func stopKeeping(_ id: String) {
        keepRules.removeAll { $0.itemID == id }
        pinStore.save(keepRules)
    }

    // MARK: Cleaning

    /// Apps that should be quit first so they don't recreate or lock files mid-clean.
    func runningApps(for items: [CleanItem]) -> [String] {
        let ids = Set(items.flatMap(\.appBundleIDs))
        return NSWorkspace.shared.runningApplications
            .filter { $0.bundleIdentifier.map(ids.contains) ?? false }
            .compactMap(\.localizedName)
            .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
    }

    func clean(_ toClean: [CleanItem], completion: (() -> Void)? = nil) {
        guard !cleaning else { return }
        cleaning = true
        lastResult = nil
        Task.detached(priority: .userInitiated) { [weak self] in
            let result = Cleaner.clean(toClean)
            await MainActor.run {
                guard let self else { return }
                self.history.insert(contentsOf: result.records, at: 0)
                self.historyStore.save(self.history)
                let failed = Set(result.failures.map(\.itemID))
                let done = Set(toClean.map(\.id)).subtracting(failed)
                self.items.removeAll { done.contains($0.id) }
                self.marked.subtract(done)
                self.lastResult = result
                self.cleaning = false
                self.disk = DiskInfo.current()
                completion?()
            }
        }
    }

    func undo(_ record: CleanupRecord) {
        do {
            let restored = try Cleaner.undo(record)
            if let i = history.firstIndex(where: { $0.id == record.id }) { history[i] = restored }
            historyStore.save(history)
            disk = DiskInfo.current()
        } catch {
            undoError = error.localizedDescription
        }
    }

    // MARK: Space map, duplicates, profiles

    func mapHome() {
        guard !mapping else { return }
        mapping = true
        mapPhase = "Mapping your home folder"
        Task.detached(priority: .userInitiated) { [weak self] in
            let root = SpaceMapper.map { name in Task { @MainActor in self?.mapPhase = "Measuring folder \(name)" } }
            await MainActor.run { self?.spaceMap = root; self?.mapping = false }
        }
    }

    func findDuplicates() {
        guard !findingDuplicates else { return }
        findingDuplicates = true
        Task.detached(priority: .userInitiated) { [weak self] in
            let sets = DuplicateFinder.find()
            await MainActor.run { self?.duplicates = sets; self?.findingDuplicates = false }
        }
    }

    func cleanDuplicates(_ files: [DuplicateFile], keepers: [String: DuplicateFile]) {
        let recipe = DuplicatesRecipe()
        let toClean = files.map { f in
            recipe.item(for: f, keeping: duplicates?.first { $0.files.contains(f) }.flatMap { keepers[$0.id] })
        }
        clean(toClean) { [weak self] in
            guard let self, let result = self.lastResult else { return }
            let gone = Set(result.records.flatMap { $0.entries.map(\.original) })
            self.duplicates = self.duplicates?.compactMap { set in
                var s = set
                s.files.removeAll { gone.contains($0.url.path) }
                return s.files.count > 1 ? s : nil
            }
        }
    }

    func loadProfiles() {
        guard !loadingProfiles else { return }
        loadingProfiles = true
        Task.detached(priority: .userInitiated) { [weak self] in
            let p = BrowserProfiles.scan()
            await MainActor.run { self?.profiles = p; self?.loadingProfiles = false }
        }
    }

    // MARK: Folders and access

    func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        panel.message = "Add folders outside your home folder, like an external drive with projects."
        if panel.runModal() == .OK {
            for u in panel.urls where !extraFolders.contains(u.path) { extraFolders.append(u.path) }
        }
    }

    static func checkFullDiskAccess() -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let tcc = home.appendingPathComponent("Library/Application Support/com.apple.TCC/TCC.db")
        if let h = try? FileHandle(forReadingFrom: tcc) { try? h.close(); return true }
        return (try? FileManager.default.contentsOfDirectory(atPath: home.appendingPathComponent("Library/Safari").path)) != nil
    }

    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    func reveal(_ urls: [URL]) {
        let existing = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        if !existing.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(existing) }
    }

    func openTrash() {
        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
    }
}
