/// Core data types shared by the scanner, the cleaner and the UI.
library;

/// What happens if an item is cleaned. Every item gets one label.
enum SafetyLevel {
  safe('Safe', 'Rebuilt locally when needed. No internet required.'),
  redownload(
    'Re-download',
    'Nothing breaks, but it will be downloaded again if a project needs it.',
  ),
  review('Review', 'Your own builds or data. Check before cleaning.'),
  manual(
    'Manual',
    "Spaceboard can't clean this. Follow the steps shown in its details.",
  );

  const SafetyLevel(this.title, this.meaning);
  final String title;
  final String meaning;
}

/// How an item is removed.
sealed class CleanupMethod {
  const CleanupMethod();
  bool get isManual => this is ManualCleanup;
  bool get isPermanent =>
      this is SimctlDeleteDevice || this is SimctlDeleteRuntime;
}

/// Moved to the Trash (Recycle Bin on Windows). History can put it back.
class TrashCleanup extends CleanupMethod {
  const TrashCleanup();
}

/// Removed with `xcrun simctl delete`. Can't be undone.
class SimctlDeleteDevice extends CleanupMethod {
  const SimctlDeleteDevice(this.udid);
  final String udid;
}

/// Removed with `xcrun simctl runtime delete`. Xcode can download it again.
class SimctlDeleteRuntime extends CleanupMethod {
  const SimctlDeleteRuntime(this.identifier);
  final String identifier;
}

/// Spaceboard only shows this. The user cleans it from its own app.
class ManualCleanup extends CleanupMethod {
  const ManualCleanup(this.steps);
  final String steps;
}

enum GroupSection {
  developer('Developer'),
  computer('Your Mac');

  const GroupSection(this.title);
  final String title;
}

/// The sidebar groups.
enum RecipeGroup {
  xcode(
    'Xcode',
    'Build data, archives, simulators and device support files.',
    GroupSection.developer,
  ),
  android(
    'Android',
    'NDK versions, emulators, system images and build tools.',
    GroupSection.developer,
  ),
  gradle(
    'Gradle',
    'Gradle distributions and the caches built from them.',
    GroupSection.developer,
  ),
  flutter(
    'Flutter & Dart',
    'Flutter SDK versions, Dart analyzer data and packages.',
    GroupSection.developer,
  ),
  node(
    'Node.js',
    'npm, Yarn, pnpm and Bun keep a copy of every package they ever downloaded.',
    GroupSection.developer,
  ),
  packages(
    'Package Managers',
    'CocoaPods, Homebrew, SwiftPM, pip, Cargo, Go, Maven, Playwright and Docker.',
    GroupSection.developer,
  ),
  apps(
    'Apps & Browsers',
    'Browser caches, editor caches, old app updates and chat media.',
    GroupSection.computer,
  ),
  large(
    'Large Files & Installers',
    "Installers, large files you haven't opened in months, and exact duplicates.",
    GroupSection.computer,
  ),
  system(
    'System',
    'Device backups, update files, logs and the Trash.',
    GroupSection.computer,
  );

  const RecipeGroup(this.title, this.subtitle, this.section);
  final String title;
  final String subtitle;
  final GroupSection section;
}

/// One thing Spaceboard found that could be cleaned.
class CleanItem {
  CleanItem({
    required this.recipeId,
    required this.recipeTitle,
    required this.group,
    required String key,
    required this.title,
    this.subtitle = '',
    required this.paths,
    required this.sizeBytes,
    required this.safety,
    required this.explanation,
    required this.whenCleaned,
    this.reason,
    this.method = const TrashCleanup(),
    this.lastUsed,
    this.inUse = false,
    this.appIds = const [],
  }) : id = '$recipeId:$key';

  final String id;
  final String recipeId;
  final String recipeTitle;
  final RecipeGroup group;
  final String title;
  final String subtitle;
  final List<String> paths;
  final int sizeBytes;
  final SafetyLevel safety;

  /// What this is.
  final String explanation;

  /// What happens when you clean it.
  final String whenCleaned;

  /// Why it got its label, e.g. "No project uses Gradle 7.5".
  final String? reason;
  final CleanupMethod method;
  final DateTime? lastUsed;

  /// A project or tool on this computer uses it. Shown, but never marked.
  final bool inUse;

  /// Apps (macOS bundle ids) that should be quit before cleaning.
  final List<String> appIds;

  /// Items Spaceboard itself can clean.
  bool get isCleanable => !inUse && !method.isManual;
}

/// "1.2 GB" with decimal units, like Finder and Explorer.
String formatBytes(int bytes) {
  if (bytes < 1000) return bytes == 0 ? 'Zero KB' : '$bytes bytes';
  const units = ['KB', 'MB', 'GB', 'TB', 'PB'];
  var v = bytes / 1000;
  var i = 0;
  while (v >= 1000 && i < units.length - 1) {
    v /= 1000;
    i++;
  }
  final digits = v >= 100 || i == 0 ? 0 : (v >= 10 ? 1 : 2);
  var s = v.toStringAsFixed(digits);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return '$s ${units[i]}';
}
