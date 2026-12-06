import Foundation

/// What the projects on this Mac actually use. Spaceboard reads project settings
/// so it never suggests cleaning something a project needs.
public struct ProjectUsage: Sendable {
    public var projectCount = 0
    public var projectNames: [String] = []
    public var gradleVersions: Set<String> = []
    public var ndkVersions: Set<String> = []
    public var buildToolsVersions: Set<String> = []
    public var fvmPinned: Set<String> = []
    public var fvmDefault: String?
    public var nodeMajors: Set<Int> = []
    public var nvmDefaultMajor: Int?
    public var cocoaPodsGitUsers: [String] = []

    public init() {}
}

public enum UsageParsers {
    static let skipDirs: Set<String> = [
        "node_modules", ".git", "build", "Pods", ".dart_tool", "DerivedData", ".gradle", ".build",
        "Library", ".Trash", "Applications", "dist", ".next", "vendor", ".venv", "venv", "__pycache__",
        ".cache", ".npm", ".pub-cache", "fvm", ".nvm", ".cargo", ".rustup", "go", ".android",
    ]

    /// Walks the project folders and reads Gradle, NDK, Flutter, Node and CocoaPods settings.
    public static func scan(roots: [URL], home: URL, maxDepth: Int = 6) -> ProjectUsage {
        var u = ProjectUsage()
        var seen = Set<String>()
        for root in roots { walk(root, depth: 0, maxDepth: maxDepth, usage: &u, seen: &seen) }
        u.fvmDefault = fvmDefault(home: home)
        u.nvmDefaultMajor = nvmDefaultMajor(home: home)
        return u
    }

    private static func walk(_ dir: URL, depth: Int, maxDepth: Int, usage u: inout ProjectUsage, seen: inout Set<String>) {
        let path = dir.resolvingSymlinksInPath().path
        guard depth <= maxDepth, !seen.contains(path) else { return }
        seen.insert(path)
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { return }
        let set = Set(names)
        var isProject = false

        let wrapper = dir.appendingPathComponent("gradle/wrapper/gradle-wrapper.properties")
        if fm.fileExists(atPath: wrapper.path), let t = FileInfoReader.readText(wrapper), let v = gradleVersion(fromWrapper: t) {
            u.gradleVersions.insert(v); isProject = true
        }
        for g in ["build.gradle", "build.gradle.kts", "app/build.gradle", "app/build.gradle.kts"] {
            let f = dir.appendingPathComponent(g)
            if let t = FileInfoReader.readText(f) {
                isProject = true
                if let n = firstMatch(#"ndkVersion\s*=?\s*["']([0-9][0-9.]*)["']"#, in: t) { u.ndkVersions.insert(n) }
                if let b = firstMatch(#"buildToolsVersion\s*=?\s*["']([0-9][0-9.]*)["']"#, in: t) { u.buildToolsVersions.insert(b) }
            }
        }
        if set.contains(".fvmrc"), let t = FileInfoReader.readText(dir.appendingPathComponent(".fvmrc")),
           let v = jsonString(t, key: "flutter") {
            u.fvmPinned.insert(v); isProject = true
        }
        if let t = FileInfoReader.readText(dir.appendingPathComponent(".fvm/fvm_config.json")),
           let v = jsonString(t, key: "flutterSdkVersion") {
            u.fvmPinned.insert(v); isProject = true
        }
        if set.contains(".nvmrc"), let t = FileInfoReader.readText(dir.appendingPathComponent(".nvmrc")),
           let m = nodeMajor(t) {
            u.nodeMajors.insert(m); isProject = true
        }
        if set.contains(".node-version"), let t = FileInfoReader.readText(dir.appendingPathComponent(".node-version")),
           let m = nodeMajor(t) {
            u.nodeMajors.insert(m); isProject = true
        }
        if set.contains("Podfile") {
            isProject = true
            if let t = FileInfoReader.readText(dir.appendingPathComponent("Podfile")), usesGitSpecs(podfile: t) {
                u.cocoaPodsGitUsers.append(dir.path)
            }
        }
        if set.contains("package.json") || set.contains("pubspec.yaml") || set.contains("Package.swift")
            || set.contains("Cargo.toml") || set.contains("go.mod") || set.contains("Gemfile")
            || names.contains(where: { $0.hasSuffix(".xcodeproj") }) {
            isProject = true
        }
        if isProject {
            u.projectCount += 1
            u.projectNames.append(dir.lastPathComponent)
        }

        for name in names where !skipDirs.contains(name) {
            if name.hasPrefix(".") && name != ".fvm" { continue }
            let child = dir.appendingPathComponent(name)
            var d: ObjCBool = false
            guard fm.fileExists(atPath: child.path, isDirectory: &d), d.boolValue else { continue }
            if name.contains(".") && ["app", "xcodeproj", "xcworkspace", "photoslibrary", "framework", "bundle"]
                .contains(child.pathExtension) { continue }
            walk(child, depth: depth + 1, maxDepth: maxDepth, usage: &u, seen: &seen)
        }
    }

    // MARK: Parsers

    /// `distributionUrl=https\://services.gradle.org/distributions/gradle-8.7-bin.zip` → "8.7"
    public static func gradleVersion(fromWrapper text: String) -> String? {
        firstMatch(#"gradle-([0-9][0-9A-Za-z.\-]*?)-(?:bin|all)\.zip"#, in: text)
    }

    /// "gradle-8.7-bin" → "8.7"
    public static func gradleVersion(fromDistFolder name: String) -> String? {
        firstMatch(#"^gradle-(.+?)-(?:bin|all)$"#, in: name)
    }

    /// "v18.17.0", "18", "lts/hydrogen" → 18 (lts names can't be resolved offline).
    public static func nodeMajor(_ text: String) -> Int? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let m = firstMatch(#"^v?([0-9]+)"#, in: t) else { return nil }
        return Int(m)
    }

    public static func usesGitSpecs(podfile text: String) -> Bool {
        text.split(separator: "\n").contains { line in
            let l = line.trimmingCharacters(in: .whitespaces)
            return !l.hasPrefix("#") && l.hasPrefix("source") && l.contains("github.com/CocoaPods/Specs")
        }
    }

    static func jsonString(_ text: String, key: String) -> String? {
        guard let d = text.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return o[key] as? String
    }

    static func fvmDefault(home: URL) -> String? {
        for p in ["fvm/default", ".fvm/default"] {
            let link = home.appendingPathComponent(p)
            if let dest = try? FileManager.default.destinationOfSymbolicLink(atPath: link.path) {
                return URL(fileURLWithPath: dest).lastPathComponent
            }
        }
        return nil
    }

    static func nvmDefaultMajor(home: URL) -> Int? {
        guard let t = FileInfoReader.readText(home.appendingPathComponent(".nvm/alias/default")) else { return nil }
        return nodeMajor(t)
    }

    public static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1,
              m.range(at: 1).location != NSNotFound else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    /// Compares dotted version strings numerically ("10.2" > "9.9").
    public static func versionLess(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: .numeric) == .orderedAscending
    }
}
