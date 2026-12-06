import Foundation

/// What happens if an item is cleaned. Every item gets one label.
public enum SafetyLevel: String, Codable, CaseIterable, Comparable, Sendable, Identifiable {
    case safe, redownload, review, manual

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .safe: return "Safe"
        case .redownload: return "Re-download"
        case .review: return "Review"
        case .manual: return "Manual"
        }
    }

    public var meaning: String {
        switch self {
        case .safe: return "Rebuilt locally when needed. No internet required."
        case .redownload: return "Nothing breaks, but it will be downloaded again if a project needs it."
        case .review: return "Your own builds or data. Check before cleaning."
        case .manual: return "Spaceboard can't clean this. Follow the steps shown in its details."
        }
    }

    public var symbol: String {
        switch self {
        case .safe: return "checkmark.shield"
        case .redownload: return "arrow.down.circle"
        case .review: return "eye"
        case .manual: return "hand.raised"
        }
    }

    private var order: Int {
        switch self { case .safe: 0; case .redownload: 1; case .review: 2; case .manual: 3 }
    }

    public static func < (lhs: SafetyLevel, rhs: SafetyLevel) -> Bool { lhs.order < rhs.order }
}

/// How an item is removed.
public enum CleanupMethod: Codable, Hashable, Sendable {
    /// Moved to the Trash. History can put it back.
    case trash
    /// Removed with `xcrun simctl delete`. Can't be undone.
    case simctlDeleteDevice(udid: String)
    /// Removed with `xcrun simctl runtime delete`. Xcode can download it again.
    case simctlDeleteRuntime(identifier: String)
    /// Spaceboard only shows this. The user cleans it from its own app.
    case manual(steps: String)

    public var isManual: Bool {
        if case .manual = self { return true }
        return false
    }

    public var isPermanent: Bool {
        switch self {
        case .simctlDeleteDevice, .simctlDeleteRuntime: return true
        default: return false
        }
    }
}

/// The sidebar groups.
public enum RecipeGroup: String, CaseIterable, Codable, Sendable, Identifiable {
    case xcode, android, gradle, flutter, node, packages, apps, large, system

    public enum Section: String, CaseIterable, Sendable {
        case developer = "Developer", yourMac = "Your Mac"
    }

    public var id: String { rawValue }

    public var section: Section {
        switch self {
        case .xcode, .android, .gradle, .flutter, .node, .packages: return .developer
        case .apps, .large, .system: return .yourMac
        }
    }

    public var title: String {
        switch self {
        case .xcode: return "Xcode"
        case .android: return "Android"
        case .gradle: return "Gradle"
        case .flutter: return "Flutter & Dart"
        case .node: return "Node.js"
        case .packages: return "Package Managers"
        case .apps: return "Apps & Browsers"
        case .large: return "Large Files & Installers"
        case .system: return "System"
        }
    }

    public var subtitle: String {
        switch self {
        case .xcode: return "Build data, archives, simulators and device support files."
        case .android: return "NDK versions, emulators, system images and build tools."
        case .gradle: return "Gradle distributions and the caches built from them."
        case .flutter: return "Flutter SDK versions, Dart analyzer data and packages."
        case .node: return "npm, Yarn, pnpm and Bun keep a copy of every package they ever downloaded."
        case .packages: return "CocoaPods, Homebrew, SwiftPM, pip, Playwright and Docker."
        case .apps: return "Browser caches, editor caches, old app updates and chat media."
        case .large: return "Installers, large files you haven't opened in months, and exact duplicates."
        case .system: return "iPhone backups, update files, logs and the Trash."
        }
    }

    public var symbol: String {
        switch self {
        case .xcode: return "hammer.fill"
        case .android: return "iphone.gen1"
        case .gradle: return "cube.fill"
        case .flutter: return "bird.fill"
        case .node: return "curlybraces"
        case .packages: return "shippingbox.fill"
        case .apps: return "macwindow.on.rectangle"
        case .large: return "doc.zipper"
        case .system: return "gearshape.2.fill"
        }
    }
}

/// One thing Spaceboard found that could be cleaned.
public struct CleanItem: Identifiable, Hashable, Sendable {
    public var id: String
    public var recipeID: String
    public var recipeTitle: String
    public var group: RecipeGroup
    public var title: String
    public var subtitle: String
    public var urls: [URL]
    public var sizeBytes: Int64
    public var safety: SafetyLevel
    /// What this is.
    public var explanation: String
    /// What happens when you clean it.
    public var whenCleaned: String
    /// Why it got its label, e.g. "No project uses Gradle 7.5".
    public var reason: String?
    public var method: CleanupMethod
    public var lastUsed: Date?
    /// A project or tool on this Mac uses it. Shown, but never marked.
    public var inUse: Bool
    /// Apps that should be quit before cleaning.
    public var appBundleIDs: [String]

    public init(recipe: any Recipe, key: String, title: String, subtitle: String = "", urls: [URL],
                sizeBytes: Int64, safety: SafetyLevel, explanation: String, whenCleaned: String,
                reason: String? = nil, method: CleanupMethod = .trash, lastUsed: Date? = nil,
                inUse: Bool = false, appBundleIDs: [String] = []) {
        self.id = recipe.id + ":" + key
        self.recipeID = recipe.id
        self.recipeTitle = recipe.title
        self.group = recipe.group
        self.title = title
        self.subtitle = subtitle
        self.urls = urls
        self.sizeBytes = sizeBytes
        self.safety = safety
        self.explanation = explanation
        self.whenCleaned = whenCleaned
        self.reason = reason
        self.method = method
        self.lastUsed = lastUsed
        self.inUse = inUse
        self.appBundleIDs = appBundleIDs
    }

    /// Items that can be marked to clean by Spaceboard itself.
    public var isCleanable: Bool { !inUse && !method.isManual }
}

public enum ByteText {
    public static func string(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
