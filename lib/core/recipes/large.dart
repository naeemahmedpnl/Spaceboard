import 'dart:io';

import '../fs.dart';
import '../models.dart';
import '../recipe.dart';
import '../usage.dart';
import 'system.dart' show shortDate;

const _packageExts = {
  'app',
  'photoslibrary',
  'bundle',
  'framework',
  'xcarchive',
  'musiclibrary',
  'tvlibrary',
};

/// Visits files under [root] up to [maxDepth] folders deep, skipping hidden names, packages and [skip].
void walkFiles(
  String root,
  int maxDepth,
  void Function(File f, FileStat s) visit, {
  Set<String> skip = const {},
  bool Function(String dir)? prune,
}) {
  void go(String dir, int depth) {
    List<FileSystemEntity> list;
    try {
      list = Directory(dir).listSync(followLinks: false);
    } catch (_) {
      return;
    }
    for (final e in list) {
      final name = baseName(e.path);
      if (name.startsWith('.')) continue;
      if (e is Directory) {
        if (depth >= maxDepth ||
            skip.contains(name) ||
            _packageExts.contains(extensionOf(name))) {
          continue;
        }
        if (prune != null && prune(e.path)) continue;
        go(e.path, depth + 1);
      } else if (e is File) {
        try {
          visit(e, e.statSync());
        } catch (_) {}
      }
    }
  }

  go(root, 0);
}

class InstallersRecipe extends Recipe {
  const InstallersRecipe();
  @override
  String get id => 'installers';
  @override
  String get title => 'Installers';
  @override
  RecipeGroup get group => RecipeGroup.large;
  @override
  String get summary =>
      'Disk images and installer packages you downloaded. Once an app is installed, its installer is just a copy you can download again.';
  static const exts = {
    'dmg',
    'pkg',
    'mpkg',
    'iso',
    'xip',
    'msi',
    'exe',
    'apk',
    'aab',
    'ipsw',
    'deb',
    'rpm',
    'appimage',
  };

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final out = <CleanItem>[];
    for (final folder in ['Downloads', 'Desktop']) {
      walkFiles(ctx.path(folder), 3, (f, s) {
        if (!exts.contains(extensionOf(f.path)) || s.size < 10000000) return;
        out.add(
          item(
            f.path,
            title: baseName(f.path),
            subtitle: ctx.tilde(dirName(f.path)),
            paths: [f.path],
            size: s.size,
            safety: SafetyLevel.redownload,
            whenCleaned: 'An installer. If the app is installed, you can download this again any time.',
            lastUsed: s.accessed.isAfter(s.modified) ? s.accessed : s.modified,
          ),
        );
      });
    }
    return out;
  }
}

class LargeOldFilesRecipe extends Recipe {
  const LargeOldFilesRecipe();
  @override
  String get id => 'large-old-files';
  @override
  String get title => "Large files you haven't opened";
  @override
  RecipeGroup get group => RecipeGroup.large;
  @override
  String get summary =>
      "Files over 500 MB in Downloads, Desktop, Documents and Movies that you haven't opened or changed in 3 months.";

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final cutoff = ctx.now.subtract(const Duration(days: 90));
    final out = <CleanItem>[];
    final folders = [
      'Downloads',
      'Desktop',
      'Documents',
      ctx.os == Os.macos ? 'Movies' : 'Videos',
    ];
    for (final folder in folders) {
      walkFiles(ctx.path(folder), 12, (f, s) {
        if (s.size < 500000000 ||
            InstallersRecipe.exts.contains(extensionOf(f.path))) {
          return;
        }
        final used = s.accessed.isAfter(s.modified) ? s.accessed : s.modified;
        if (!used.isBefore(cutoff)) return;
        out.add(
          item(
            f.path,
            title: baseName(f.path),
            subtitle: ctx.tilde(dirName(f.path)),
            paths: [f.path],
            size: s.size,
            safety: SafetyLevel.review,
            whenCleaned: 'Moves to the Trash. History can put it back until you empty the Trash.',
            reason:
                'Not opened or changed since ${shortDate(used)}. Only you know if you still need it.',
            lastUsed: used,
          ),
        );
      }, skip: UsageParsers.skipDirs);
    }
    return out;
  }
}
