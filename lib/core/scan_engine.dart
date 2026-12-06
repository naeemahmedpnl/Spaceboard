/// Runs every recipe for this OS. Scanning never changes anything.
library;

import 'dart:async';
import 'dart:isolate';

import 'fs.dart';
import 'models.dart';
import 'recipe.dart';
import 'recipes/android.dart';
import 'recipes/apps.dart';
import 'recipes/gradle_flutter.dart';
import 'recipes/large.dart';
import 'recipes/packages.dart';
import 'recipes/system.dart';
import 'recipes/xcode.dart';
import 'usage.dart';

class ScanResult {
  ScanResult(this.items, this.usage, this.duration, this.date);
  final List<CleanItem> items;
  final ProjectUsage usage;
  final Duration duration;
  final DateTime date;
}

class ScanEngine {
  static const List<Recipe> allRecipes = [
    BrowserCachesRecipe(),
    EditorCachesRecipe(),
    DerivedDataRecipe(),
    ArchivesRecipe(),
    DeviceSupportRecipe(),
    SimulatorDevicesRecipe(),
    SimulatorRuntimesRecipe(),
    xcodeDocsRecipe,
    GradleDistributionsRecipe(),
    GradleCachesRecipe(),
    AndroidSdkRecipe(),
    OldAndroidStudioRecipe(),
    FlutterRecipe(),
    packageCachesRecipe,
    nodeCachesRecipe,
    NodeVersionsRecipe(),
    CocoaPodsReposRecipe(),
    appLogsRecipe,
    mailDownloadsRecipe,
    iosUpdatesRecipe,
    AppUpdatesRecipe(),
    DeviceBackupsRecipe(),
    TrashRecipe(),
    InstallersRecipe(),
    LargeOldFilesRecipe(),
    dockerRecipe,
    chatMediaRecipe,
  ];

  static List<Recipe> recipesFor(Os os) =>
      allRecipes.where((r) => r.platforms.contains(os)).toList();

  /// Groups that can have items on this OS (the sidebar hides the rest).
  static Set<RecipeGroup> groupsFor(Os os) => {
    for (final r in recipesFor(os)) r.group,
  };

  /// Folders checked for projects: the home folder's own folders plus any the user added.
  static List<String> projectRoots(String home, List<String> extra) {
    const skip = {
      'Library',
      'Applications',
      'Movies',
      'Music',
      'Pictures',
      'Public',
      'AppData',
      'Videos',
      'snap',
    };
    final base = FileInfo.children(home).where((p) {
      final n = baseName(p);
      return !n.startsWith('.') && !skip.contains(n) && FileInfo.isDirectory(p);
    });
    return [...base, ...extra];
  }

  /// Reads the projects, then runs the recipes in parallel background isolates.
  static Future<ScanResult> run({
    required String home,
    List<String> extraRoots = const [],
    Os? os,
    void Function(String phase)? progress,
    int parallel = 6,
  }) async {
    final start = DateTime.now();
    final system = os ?? currentOs;
    progress?.call('Reading your projects');
    final roots = projectRoots(home, extraRoots);
    final usage = await _usageInIsolate(roots, home);
    final ctx = ScanContext(home: home, usage: usage, os: system);

    progress?.call('Measuring files');
    final recipes = recipesFor(system);
    final results = List<List<CleanItem>>.filled(recipes.length, const []);
    var next = 0;
    Future<void> worker() async {
      while (next < recipes.length) {
        final i = next++;
        final recipe = recipes[i];
        try {
          results[i] = await _recipeInIsolate(recipe, ctx);
        } catch (_) {
          results[i] = const [];
        }
        progress?.call('Measuring ${recipe.title.toLowerCase()}');
      }
    }

    await Future.wait([for (var w = 0; w < parallel; w++) worker()]);
    // Drop duplicate ids (two globs that met the same folder).
    final seen = <String>{};
    final items = [for (final list in results) ...list]
        .where((i) => seen.add(i.id))
        .toList();
    return ScanResult(
      items,
      usage,
      DateTime.now().difference(start),
      DateTime.now(),
    );
  }
}

// Isolate entry points live in their own functions so the closures sent to the isolate capture
// only their arguments, never a caller's callbacks (which may hold objects that can't be sent).
Future<ProjectUsage> _usageInIsolate(List<String> roots, String home) =>
    Isolate.run(() => UsageParsers.scan(roots, home));
Future<List<CleanItem>> _recipeInIsolate(Recipe recipe, ScanContext ctx) =>
    Isolate.run(() => recipe.scan(ctx));
