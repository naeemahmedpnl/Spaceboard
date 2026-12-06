/// The recipe system: a recipe knows one kind of leftover and how to label it.
library;

import 'fs.dart';
import 'models.dart';
import 'usage.dart';

/// Everything a recipe needs to decide what to suggest.
class ScanContext {
  ScanContext({
    required this.home,
    required this.usage,
    required this.os,
    DateTime? now,
  }) : now = now ?? DateTime.now();

  final String home;
  final ProjectUsage usage;
  final Os os;
  final DateTime now;

  String path(String rel) => joinPath(home, rel);
  List<String> glob(String pattern) => Glob.expand(pattern, home);
  bool exists(String rel) => FileInfo.exists(path(rel));

  /// "~/Library/Caches/pip" for display.
  String tilde(String p) => p.startsWith(home)
      ? '~${p.substring(home.length).replaceAll(sep, '/')}'
      : p;

  /// The relative path for this OS (null: the thing doesn't exist on this OS).
  T? pick<T>({T? mac, T? windows, T? linux}) => switch (os) {
    Os.macos => mac,
    Os.windows => windows,
    Os.linux => linux,
  };
}

abstract class Recipe {
  const Recipe();
  String get id;
  String get title;
  RecipeGroup get group;
  String get summary;

  /// Operating systems this recipe looks on.
  Set<Os> get platforms => const {Os.macos, Os.windows, Os.linux};

  Future<List<CleanItem>> scan(ScanContext ctx);

  CleanItem item(
    String key, {
    required String title,
    String subtitle = '',
    required List<String> paths,
    required int size,
    required SafetyLevel safety,
    String? explanation,
    required String whenCleaned,
    String? reason,
    CleanupMethod method = const TrashCleanup(),
    DateTime? lastUsed,
    bool inUse = false,
    List<String> apps = const [],
  }) => CleanItem(
    recipeId: id,
    recipeTitle: this.title,
    group: group,
    key: key,
    title: title,
    subtitle: subtitle,
    paths: paths,
    sizeBytes: size,
    safety: safety,
    explanation: explanation ?? summary,
    whenCleaned: whenCleaned,
    reason: reason,
    method: method,
    lastUsed: lastUsed,
    inUse: inUse,
    appIds: apps,
  );
}

DateTime? latest(Iterable<DateTime?> dates) {
  DateTime? best;
  for (final d in dates) {
    if (d != null && (best == null || d.isAfter(best))) best = d;
  }
  return best;
}

/// One folder (or glob) that becomes one item. Patterns are relative to the home folder, per OS.
class PathSpec {
  const PathSpec(
    this.title, {
    this.mac = const [],
    this.windows = const [],
    this.linux = const [],
    this.subtitle = '',
    this.apps = const [],
    this.exclude = const {},
  });

  /// Same relative paths on every OS (like `~/.gradle`).
  const PathSpec.everywhere(
    this.title,
    List<String> patterns, {
    this.subtitle = '',
    this.apps = const [],
    this.exclude = const {},
  }) : mac = patterns,
       windows = patterns,
       linux = patterns;

  final String title;
  final List<String> mac, windows, linux;
  final String subtitle;
  final List<String> apps;

  /// Names left out after expanding, e.g. folders another item already covers.
  final Set<String> exclude;

  List<String> patternsFor(Os os) => switch (os) {
    Os.macos => mac,
    Os.windows => windows,
    Os.linux => linux,
  };
}

/// A recipe made of fixed locations with the same label.
class PathRecipe extends Recipe {
  const PathRecipe({
    required this.id,
    required this.title,
    required this.group,
    required this.summary,
    required this.safety,
    required this.whenCleaned,
    required this.specs,
    this.method = const TrashCleanup(),
    this.minimumBytes = 1000000,
    this.only,
  });

  @override
  final String id, title, summary;
  @override
  final RecipeGroup group;
  final SafetyLevel safety;
  final String whenCleaned;
  final List<PathSpec> specs;
  final CleanupMethod method;
  final int minimumBytes;
  final Set<Os>? only;

  @override
  Set<Os> get platforms => only ?? super.platforms;

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final out = <CleanItem>[];
    for (final spec in specs) {
      final paths = [for (final p in spec.patternsFor(ctx.os)) ...ctx.glob(p)]
          .where((p) => !spec.exclude.contains(baseName(p)))
          .toList();
      if (paths.isEmpty) continue;
      final size = Sizer.sizeOfAll(paths);
      if (size < minimumBytes) continue;
      out.add(
        item(
          spec.title,
          title: spec.title,
          subtitle: spec.subtitle.isNotEmpty
              ? spec.subtitle
              : (paths.length == 1
                    ? ctx.tilde(paths.first)
                    : '${paths.length} folders'),
          paths: paths,
          size: size,
          safety: safety,
          whenCleaned: whenCleaned,
          method: method,
          lastUsed: latest(paths.map(FileInfo.modified)),
          apps: spec.apps,
        ),
      );
    }
    return out;
  }
}
