import Foundation
import SpaceboardCore

/// `Spaceboard --self-check` runs a full scan without a window and prints what it found.
/// It only reads; nothing is moved or deleted.
enum SelfCheck {
    static func run() {
        let r = ScanEngine.run()
        print(String(format: "scan: %.1fs, %d items, %d projects", r.duration, r.items.count, r.usage.projectCount))
        for g in RecipeGroup.allCases {
            let list = r.items.filter { $0.group == g }
            guard !list.isEmpty else { continue }
            let total = list.reduce(0) { $0 + $1.sizeBytes }
            print("  \(g.title): \(ByteText.string(total)) in \(list.count) items")
            for i in list.sorted(by: { $0.sizeBytes > $1.sizeBytes }).prefix(3) {
                print("    - \(i.title) [\(i.safety.title)\(i.inUse ? ", in use" : "")] \(ByteText.string(i.sizeBytes))")
            }
        }
        for l in SafetyLevel.allCases {
            let t = r.items.filter { $0.safety == l && $0.isCleanable }.reduce(0) { $0 + $1.sizeBytes }
            print("  \(l.title): \(ByteText.string(t))")
        }
        print("  usage: gradle \(r.usage.gradleVersions.sorted()), ndk \(r.usage.ndkVersions.sorted()), flutter \(r.usage.fvmPinned.sorted()), node \(r.usage.nodeMajors.sorted())")
    }
}
