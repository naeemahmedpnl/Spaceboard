import Foundation

// MARK: - Xcode

public struct DerivedDataRecipe: Recipe {
    public let id = "derived-data"
    public let title = "Build products and index"
    public let group = RecipeGroup.xcode
    public let summary = "Xcode keeps build products and the code index for every project here. It rebuilds them on the next build. Swift packages inside are kept, so nothing is downloaded again."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        ctx.glob("Library/Developer/Xcode/DerivedData/*").compactMap { dir in
            guard FileInfoReader.isDirectory(dir) else { return nil }
            let parts = FileInfoReader.children(dir).filter { $0.lastPathComponent != "SourcePackages" }
            let size = Sizer.size(of: parts)
            guard size >= 1_000_000 else { return nil }
            var name = dir.lastPathComponent
            if let dash = name.lastIndex(of: "-") { name = String(name[..<dash]) }
            return CleanItem(recipe: self, key: dir.lastPathComponent, title: name, subtitle: "Build products and index",
                             urls: parts, sizeBytes: size, safety: .safe, explanation: summary,
                             whenCleaned: "Xcode rebuilds this locally on the next build. No internet needed.",
                             lastUsed: FileInfoReader.modified(dir), appBundleIDs: ["com.apple.dt.Xcode"])
        }
    }
}

public struct ArchivesRecipe: Recipe {
    public let id = "xcode-archives"
    public let title = "Archives"
    public let group = RecipeGroup.xcode
    public let summary = "Every time you archive an app, Xcode stores the build and its debug symbols here. You need them to read crash reports for that version. They can't be rebuilt exactly."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        let sixMonths = ctx.now.addingTimeInterval(-182 * 86_400)
        return ctx.glob("Library/Developer/Xcode/Archives/*/*.xcarchive").compactMap { a in
            let size = Sizer.size(of: a)
            guard size > 0 else { return nil }
            let info = NSDictionary(contentsOf: a.appendingPathComponent("Info.plist"))
            let name = info?["Name"] as? String ?? a.deletingPathExtension().lastPathComponent
            let date = info?["CreationDate"] as? Date ?? FileInfoReader.modified(a)
            let props = info?["ApplicationProperties"] as? [String: Any]
            let version = props?["CFBundleShortVersionString"] as? String
            let recent = (date ?? .distantPast) > sixMonths
            return CleanItem(recipe: self, key: a.path, title: version.map { "\(name) \($0)" } ?? name,
                             subtitle: date.map { DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .none) } ?? "",
                             urls: [a], sizeBytes: size, safety: .review, explanation: summary,
                             whenCleaned: "Crash reports for this build can no longer be symbolicated.",
                             reason: recent
                                ? "Made in the last 6 months. Keep it to read crash reports for this release."
                                : "Older than 6 months. Keep it only if this version is still live and you read its crash reports.",
                             lastUsed: date)
        }
    }
}

public struct DeviceSupportRecipe: Recipe {
    public let id = "device-support"
    public let title = "Device support files"
    public let group = RecipeGroup.xcode
    public let summary = "When you plug in an iPhone, Xcode copies debug symbols for its iOS version here. Old versions stay behind after the phone updates. Xcode copies them again from the phone if needed."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        ["iOS", "watchOS", "tvOS", "visionOS"].flatMap { os in
            ctx.glob("Library/Developer/Xcode/\(os) DeviceSupport/*").compactMap { d -> CleanItem? in
                let size = Sizer.size(of: d)
                guard size >= 1_000_000 else { return nil }
                return CleanItem(recipe: self, key: d.path, title: "\(os) \(d.lastPathComponent)", subtitle: "\(os) DeviceSupport",
                                 urls: [d], sizeBytes: size, safety: .redownload, explanation: summary,
                                 whenCleaned: "If a device on this version is plugged in again, Xcode copies these back from it (no internet, a few minutes).",
                                 lastUsed: FileInfoReader.modified(d))
            }
        }
    }
}

public struct SimulatorDevicesRecipe: Recipe {
    public let id = "simulator-devices"
    public let title = "Simulators"
    public let group = RecipeGroup.xcode
    public let summary = "Each simulator keeps the apps you installed on it, their data and caches. Simulators whose iOS version was removed can't start anymore and are pure leftovers."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        guard FileInfoReader.exists(ctx.url("Library/Developer/CoreSimulator/Devices")) else { return [] }
        let out = Shell.run("/usr/bin/xcrun", ["simctl", "list", "devices", "-j"], timeout: 30)
        guard out.status == 0, let data = out.stdout.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let byRuntime = json["devices"] as? [String: [[String: Any]]] else { return [] }
        let twoWeeks = ctx.now.addingTimeInterval(-14 * 86_400)
        let iso = ISO8601DateFormatter()
        var items: [CleanItem] = []
        for (runtime, devices) in byRuntime {
            let osName = runtime.components(separatedBy: ".").last?
                .replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: " ([0-9]+) ", with: " $1.", options: .regularExpression) ?? runtime
            for d in devices {
                guard let udid = d["udid"] as? String, let name = d["name"] as? String else { continue }
                let dataPath = (d["dataPath"] as? String).map { URL(fileURLWithPath: $0).deletingLastPathComponent() }
                    ?? ctx.url("Library/Developer/CoreSimulator/Devices/\(udid)")
                let size = (d["dataPathSize"] as? NSNumber)?.int64Value ?? Sizer.size(of: dataPath)
                guard size >= 1_000_000 else { continue }
                let available = d["isAvailable"] as? Bool ?? true
                let booted = (d["state"] as? String) == "Booted"
                let lastBooted = (d["lastBootedAt"] as? String).flatMap { iso.date(from: $0) } ?? FileInfoReader.modified(dataPath)
                let recent = (lastBooted ?? .distantPast) > twoWeeks
                let reason: String
                let safety: SafetyLevel
                if !available { reason = "Its iOS runtime is gone, so it can't start anymore."; safety = .safe }
                else if booted { reason = "Running right now."; safety = .review }
                else if recent { reason = "A simulator used it in the last two weeks."; safety = .review }
                else { reason = "Holds the test apps you installed and their data. Deleting removes it from Xcode's device list."; safety = .review }
                items.append(CleanItem(recipe: self, key: udid, title: name, subtitle: osName, urls: [dataPath],
                                       sizeBytes: size, safety: safety, explanation: summary,
                                       whenCleaned: "Removed with Xcode's own tool (xcrun simctl). This can't be undone.",
                                       reason: reason, method: .simctlDeleteDevice(udid: udid), lastUsed: lastBooted,
                                       inUse: booted, appBundleIDs: ["com.apple.iphonesimulator"]))
            }
        }
        return items
    }
}

public struct SimulatorRuntimesRecipe: Recipe {
    public let id = "simulator-runtimes"
    public let title = "Simulator Runtimes"
    public let group = RecipeGroup.xcode
    public let summary = "A runtime is a whole copy of iOS (about 8 GB) that simulators boot from. Xcode can download any runtime again from Settings › Components."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        let out = Shell.run("/usr/bin/xcrun", ["simctl", "runtime", "list", "-j"], timeout: 30)
        guard out.status == 0, let data = out.stdout.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] else { return [] }
        struct R { let id: String; let runtime: String; let platform: String; let version: String; let size: Int64; let lastUsed: Date?; let deletable: Bool }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let runtimes: [R] = json.values.compactMap { r in
            guard let id = r["identifier"] as? String else { return nil }
            let rid = r["runtimeIdentifier"] as? String ?? id
            let platform = rid.components(separatedBy: ".").last?.components(separatedBy: "-").first ?? "iOS"
            let last = (r["lastUsedAt"] as? String).flatMap { iso.date(from: $0) ?? ISO8601DateFormatter().date(from: $0) }
            return R(id: id, runtime: rid, platform: platform, version: r["version"] as? String ?? "",
                     size: (r["sizeBytes"] as? NSNumber)?.int64Value ?? 0, lastUsed: last, deletable: r["deletable"] as? Bool ?? true)
        }
        let newest = Dictionary(grouping: runtimes, by: \.platform).compactMapValues { list in
            list.max { UsageParsers.versionLess($0.version, $1.version) }?.id
        }
        return runtimes.filter { $0.size > 0 && $0.deletable }.map { r in
            let isNewest = newest[r.platform] == r.id
            return CleanItem(recipe: self, key: r.id, title: "\(r.platform) \(r.version)", subtitle: "Simulator runtime",
                             urls: [], sizeBytes: r.size, safety: isNewest ? .review : .redownload, explanation: summary,
                             whenCleaned: "Removed with Xcode's own tool. Xcode can download it again from Settings › Components.",
                             reason: isNewest ? "The newest runtime for this platform. Xcode uses it by default."
                                             : "A newer runtime is installed. Xcode can download this one again if you need to test on it.",
                             method: .simctlDeleteRuntime(identifier: r.id), lastUsed: r.lastUsed, inUse: isNewest)
        }
    }
}

// MARK: - Gradle

public struct GradleDistributionsRecipe: Recipe {
    public let id = "gradle-dists"
    public let title = "Gradle Distributions"
    public let group = RecipeGroup.gradle
    public let summary = "Each project's gradle-wrapper.properties names a Gradle version, and the wrapper downloads it here. Versions no project names anymore are leftovers."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        ctx.glob(".gradle/wrapper/dists/gradle-*").compactMap { d in
            guard let version = UsageParsers.gradleVersion(fromDistFolder: d.lastPathComponent) else { return nil }
            let size = Sizer.size(of: d)
            guard size > 0 else { return nil }
            let complete = !ctx.glob(".gradle/wrapper/dists/\(d.lastPathComponent)/*/*.ok").isEmpty
            let used = ctx.usage.gradleVersions.contains(version)
            let (safety, reason): (SafetyLevel, String) =
                !complete ? (.safe, "Incomplete download. Gradle can't use it as is.")
                : used ? (.redownload, "A project or tool on this Mac uses it. Keep it.")
                : (.redownload, "No project's wrapper asks for this version. It is downloaded again only if one does.")
            return CleanItem(recipe: self, key: d.lastPathComponent, title: "Gradle \(version)",
                             subtitle: d.lastPathComponent, urls: [d], sizeBytes: size, safety: safety, explanation: summary,
                             whenCleaned: "Gradle downloads it again automatically if a project still needs it.",
                             reason: reason, lastUsed: FileInfoReader.modified(d), inUse: used && complete)
        }
    }
}

public struct GradleCachesRecipe: Recipe {
    public let id = "gradle-caches"
    public let title = "Gradle caches"
    public let group = RecipeGroup.gradle
    public let summary = "Every Gradle version keeps its own compiled build scripts and transformed libraries in ~/.gradle/caches/<version>. They are rebuilt locally from the downloaded libraries, so no internet is needed."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        var items: [CleanItem] = []
        for d in ctx.glob(".gradle/caches/[0-9]*") {
            let version = d.lastPathComponent
            let size = Sizer.size(of: d)
            guard size >= 1_000_000 else { continue }
            let used = ctx.usage.gradleVersions.contains(version)
            items.append(CleanItem(recipe: self, key: version, title: "Gradle \(version) caches", subtitle: "~/.gradle/caches/\(version)",
                                   urls: [d], sizeBytes: size, safety: .safe, explanation: summary,
                                   whenCleaned: "Rebuilt locally the next time a project builds with this version.",
                                   reason: used ? "A project uses Gradle \(version). Cleaning makes its next build slower." : "No project uses Gradle \(version).",
                                   lastUsed: FileInfoReader.modified(d)))
        }
        let libs = ctx.glob(".gradle/caches/modules-2")
        if !libs.isEmpty, case let s = Sizer.size(of: libs), s >= 1_000_000 {
            items.append(CleanItem(recipe: self, key: "modules", title: "Downloaded libraries", subtitle: "~/.gradle/caches/modules-2",
                                   urls: libs, sizeBytes: s, safety: .redownload,
                                   explanation: "Every library your projects downloaded.",
                                   whenCleaned: "The next build downloads what it needs again."))
        }
        let outputs = ctx.glob(".gradle/caches/build-cache-*") + ctx.glob(".gradle/caches/transforms-*") + ctx.glob(".gradle/caches/jars-*")
        if !outputs.isEmpty, case let s = Sizer.size(of: outputs), s >= 1_000_000 {
            items.append(CleanItem(recipe: self, key: "outputs", title: "Outputs of earlier builds", subtitle: "Caches shared by every Gradle version",
                                   urls: outputs, sizeBytes: s, safety: .safe,
                                   explanation: "Caches shared by every Gradle version: build outputs and transformed libraries.",
                                   whenCleaned: "Rebuilt locally. No internet required."))
        }
        let logs = ctx.glob(".gradle/daemon/*/*.log")
        if !logs.isEmpty, case let s = Sizer.size(of: logs), s >= 1_000_000 {
            items.append(CleanItem(recipe: self, key: "daemon-logs", title: "Gradle daemon logs", subtitle: "~/.gradle/daemon",
                                   urls: logs, sizeBytes: s, safety: .safe, explanation: "Log files from old Gradle daemons.",
                                   whenCleaned: "New daemons write new logs."))
        }
        return items
    }
}

// MARK: - Android SDK

public struct AndroidSDKRecipe: Recipe {
    public let id = "android-sdk"
    public let title = "Android SDK"
    public let group = RecipeGroup.android
    public let summary = "NDK versions, emulators, system images and build tools."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        let sdk = "Library/Android/sdk"
        var items: [CleanItem] = []

        // NDK
        for d in ctx.glob("\(sdk)/ndk/*") {
            let v = d.lastPathComponent
            let size = Sizer.size(of: d)
            guard size > 0 else { continue }
            let complete = FileInfoReader.exists(d.appendingPathComponent("source.properties"))
            let used = ctx.usage.ndkVersions.contains(v)
            items.append(CleanItem(recipe: self, key: "ndk-\(v)", title: "NDK \(v)", subtitle: "Native Development Kit", urls: [d],
                                   sizeBytes: size, safety: complete ? .redownload : .safe,
                                   explanation: "The Native Development Kit compiles C/C++ code for Android (about 2–3 GB per version). Spaceboard checks every build.gradle to see which versions are used.",
                                   whenCleaned: "Android Studio downloads it again if a project asks for it.",
                                   reason: !complete ? "Incomplete install (no source.properties). It can't be used as is."
                                          : used ? "A project on this Mac uses it. Keep it."
                                          : "No project on this Mac asks for this version. Android Studio downloads it again if one does.",
                                   lastUsed: FileInfoReader.modified(d), inUse: used && complete))
        }

        // Build tools: keep the newest, flag older ones nothing asks for.
        let tools = ctx.glob("\(sdk)/build-tools/*").sorted { UsageParsers.versionLess($0.lastPathComponent, $1.lastPathComponent) }
        for (i, d) in tools.enumerated() {
            let v = d.lastPathComponent
            let newest = i == tools.count - 1
            let used = ctx.usage.buildToolsVersions.contains(v) || newest
            let size = Sizer.size(of: d)
            guard size > 0 else { continue }
            items.append(CleanItem(recipe: self, key: "bt-\(v)", title: "Build tools \(v)", subtitle: "build-tools", urls: [d],
                                   sizeBytes: size, safety: .redownload,
                                   explanation: "Build tools package Android apps. Gradle downloads the exact version a project needs on its own, so older versions usually just pile up.",
                                   whenCleaned: "Gradle downloads it again if a project needs it.",
                                   reason: newest ? "Newest installed version." : used ? "A project asks for this version." : "No project asks for this version.",
                                   inUse: used))
        }

        // Emulators and the system images they use.
        var usedImages = Set<String>()
        var lastAVD: URL?
        let avds = ctx.glob(".android/avd/*.avd")
        for a in avds {
            if let cfg = FileInfoReader.readText(a.appendingPathComponent("config.ini")),
               let img = UsageParsers.firstMatch(#"image\.sysdir\.1\s*=\s*(.+)$"#, in: cfg) {
                usedImages.insert(img.trimmingCharacters(in: CharacterSet(charactersIn: "/ \r")))
            }
            if (FileInfoReader.modified(a) ?? .distantPast) > (lastAVD.flatMap(FileInfoReader.modified) ?? .distantPast) { lastAVD = a }
        }
        for a in avds {
            let size = Sizer.size(of: a)
            guard size > 0 else { continue }
            let name = a.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ")
            items.append(CleanItem(recipe: self, key: "avd-\(a.lastPathComponent)", title: name, subtitle: "Android Emulator", urls: [a],
                                   sizeBytes: size, safety: .review,
                                   explanation: "Each emulator (AVD) stores its own disk with installed apps, data and snapshots. Deleting one keeps the system image, so you can create it again without a download.",
                                   whenCleaned: "The emulator, its apps and data are gone. Create it again from Device Manager.",
                                   reason: a == lastAVD ? "Your most recently used emulator." : nil,
                                   lastUsed: FileInfoReader.modified(a), appBundleIDs: ["com.google.android.studio"]))
        }
        for img in ctx.glob("\(sdk)/system-images/*/*/*") {
            let rel = img.path.replacingOccurrences(of: ctx.url(sdk).path + "/", with: "")
            let size = Sizer.size(of: img)
            guard size > 0 else { continue }
            let used = usedImages.contains(rel)
            items.append(CleanItem(recipe: self, key: "img-\(rel)", title: rel.replacingOccurrences(of: "system-images/", with: ""),
                                   subtitle: "System image", urls: [img], sizeBytes: size, safety: .redownload,
                                   explanation: "A system image is the Android version an emulator boots (about 2 GB each). An image no emulator points to is only needed when you create a new emulator with it.",
                                   whenCleaned: "SDK Manager downloads it again if you create an emulator on this version.",
                                   reason: used ? "Used by an emulator. Keep it." : "No emulator uses it. SDK Manager downloads it again if you create one on this version.",
                                   inUse: used))
        }
        return items
    }
}

public struct OldAndroidStudioRecipe: Recipe {
    public let id = "old-android-studio"
    public let title = "Old Android Studio Data"
    public let group = RecipeGroup.android
    public let summary = "Each Android Studio version keeps its own caches, logs and settings folder. Older versions stay behind after an upgrade."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        let roots = ["Library/Application Support/Google", "Library/Caches/Google", "Library/Logs/Google"]
        var byVersion: [String: [URL]] = [:]
        for r in roots {
            for d in ctx.glob("\(r)/AndroidStudio*") {
                let v = String(d.lastPathComponent.dropFirst("AndroidStudio".count))
                byVersion[v, default: []].append(d)
            }
        }
        guard !byVersion.isEmpty else { return [] }
        var installed: String?
        if let info = NSDictionary(contentsOfFile: "/Applications/Android Studio.app/Contents/Info.plist"),
           let v = info["CFBundleShortVersionString"] as? String {
            installed = byVersion.keys.first { v.hasPrefix($0) || $0.hasPrefix(v) }
        }
        let current = installed ?? byVersion.keys.max(by: UsageParsers.versionLess)
        return byVersion.compactMap { v, urls in
            let size = Sizer.size(of: urls)
            guard size >= 1_000_000 else { return nil }
            let isCurrent = v == current
            return CleanItem(recipe: self, key: v, title: "Android Studio \(v)", subtitle: "Caches, logs and settings",
                             urls: urls, sizeBytes: size, safety: isCurrent ? .review : .safe, explanation: summary,
                             whenCleaned: isCurrent ? "Android Studio rebuilds its caches; settings would be reset." : "Nothing changes for the Android Studio you use.",
                             reason: isCurrent ? "Settings of the Android Studio you have installed." : "Belongs to Android Studio \(v), which isn't installed anymore.",
                             lastUsed: urls.compactMap(FileInfoReader.modified).max(), inUse: isCurrent,
                             appBundleIDs: ["com.google.android.studio"])
        }
    }
}

// MARK: - Flutter

public struct FlutterRecipe: Recipe {
    public let id = "flutter"
    public let title = "Flutter"
    public let group = RecipeGroup.flutter
    public let summary = "Flutter SDK versions, Dart analyzer data and packages."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        var items: [CleanItem] = []
        for d in ctx.glob("fvm/versions/*") + ctx.glob(".fvm/versions/*") {
            let v = d.lastPathComponent
            let size = Sizer.size(of: d)
            guard size > 0 else { continue }
            let pinned = ctx.usage.fvmPinned.contains(v)
            let isDefault = ctx.usage.fvmDefault == v
            let channel = ["stable", "beta", "master", "main", "dev"].contains(v)
            let reason = isDefault ? "Your global fvm default."
                : pinned ? "A project pins Flutter \(v). Keep it."
                : channel ? "A channel checkout, used by `fvm use \(v)`."
                : "No project pins Flutter \(v). fvm downloads it again if one does."
            items.append(CleanItem(recipe: self, key: "fvm-\(v)", title: "Flutter \(v)", subtitle: "fvm version", urls: [d],
                                   sizeBytes: size, safety: .redownload,
                                   explanation: "fvm installs one full Flutter SDK (2–3 GB) per version. Spaceboard reads every .fvmrc to see which versions your projects pin.",
                                   whenCleaned: "fvm downloads it again if a project pins it.",
                                   reason: reason, lastUsed: FileInfoReader.modified(d), inUse: pinned || isDefault))
        }
        let pub = ctx.glob(".pub-cache/hosted") + ctx.glob(".pub-cache/git")
        if !pub.isEmpty, case let s = Sizer.size(of: pub), s >= 1_000_000 {
            items.append(CleanItem(recipe: self, key: "pub", title: "Dart and Flutter packages", subtitle: "~/.pub-cache",
                                   urls: pub, sizeBytes: s, safety: .redownload,
                                   explanation: "Every Dart and Flutter package your projects downloaded. Global tools you activated are kept.",
                                   whenCleaned: "`flutter pub get` downloads the packages each project needs again."))
        }
        let dart = ctx.glob(".dartServer")
        if !dart.isEmpty, case let s = Sizer.size(of: dart), s >= 1_000_000 {
            items.append(CleanItem(recipe: self, key: "dart-server", title: "Dart Analyzer Cache", subtitle: "~/.dartServer",
                                   urls: dart, sizeBytes: s, safety: .safe,
                                   explanation: "The Dart analysis server caches what it learns about your code here. It rebuilds it when you open a project.",
                                   whenCleaned: "Rebuilt locally the next time your editor analyzes a project."))
        }
        return items
    }
}

// MARK: - Node and CocoaPods

public struct NodeVersionsRecipe: Recipe {
    public let id = "nvm-versions"
    public let title = "Node versions"
    public let group = RecipeGroup.node
    public let summary = "nvm keeps each Node.js version you installed. Spaceboard reads every .nvmrc and your nvm default."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        let versions = ctx.glob(".nvm/versions/node/v*")
        return versions.compactMap { d in
            let v = d.lastPathComponent
            guard let major = UsageParsers.nodeMajor(v) else { return nil }
            let size = Sizer.size(of: d)
            guard size > 0 else { return nil }
            let isDefault = ctx.usage.nvmDefaultMajor == major
            let used = ctx.usage.nodeMajors.contains(major)
            let only = versions.count == 1
            let reason = only ? "Your only Node version." : isDefault ? "Your nvm default." : used ? "A project asks for Node \(major)."
                : "Nothing asks for Node \(major). nvm downloads it again with `nvm install \(major)`."
            return CleanItem(recipe: self, key: v, title: "Node \(v)", subtitle: "nvm", urls: [d], sizeBytes: size,
                             safety: .redownload, explanation: summary,
                             whenCleaned: "Global npm packages installed for this version go with it.",
                             reason: reason, lastUsed: FileInfoReader.modified(d), inUse: only || isDefault || used)
        }
    }
}

public struct CocoaPodsReposRecipe: Recipe {
    public let id = "cocoapods-repos"
    public let title = "CocoaPods spec repos"
    public let group = RecipeGroup.packages
    public let summary = "CocoaPods used to clone the whole public specs repo (5+ GB) with git. Modern CocoaPods uses the small 'trunk' CDN instead, unless a Podfile still names the git repo as a source."
    public init() {}

    public func scan(_ ctx: ScanContext) -> [CleanItem] {
        ctx.glob(".cocoapods/repos/*").compactMap { d in
            let name = d.lastPathComponent
            let size = Sizer.size(of: d)
            guard size >= 1_000_000 else { return nil }
            let gitUsers = ctx.usage.cocoaPodsGitUsers
            switch name {
            case "master", "cocoapods":
                let used = !gitUsers.isEmpty
                return CleanItem(recipe: self, key: name, title: "Public specs repo (git)", subtitle: "~/.cocoapods/repos/\(name)",
                                 urls: [d], sizeBytes: size, safety: .redownload, explanation: summary,
                                 whenCleaned: "Cloned again only if a Podfile names the git specs source.",
                                 reason: used ? "\(gitUsers.count) Podfile(s) still use the git specs source in their Podfile."
                                              : "No Podfile on this Mac uses the git specs source; CocoaPods uses the CDN instead.",
                                 inUse: used)
            case "trunk":
                return CleanItem(recipe: self, key: name, title: "Trunk CDN index", subtitle: "~/.cocoapods/repos/trunk",
                                 urls: [d], sizeBytes: size, safety: .safe, explanation: summary,
                                 whenCleaned: "Index of the CDN source. CocoaPods rebuilds it on the next `pod install`.")
            default:
                return CleanItem(recipe: self, key: name, title: name, subtitle: "~/.cocoapods/repos/\(name)",
                                 urls: [d], sizeBytes: size, safety: .review, explanation: summary,
                                 whenCleaned: "Projects using this spec repo need it added again.",
                                 reason: "A private or custom spec repo.")
            }
        }
    }
}
