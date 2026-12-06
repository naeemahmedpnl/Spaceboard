/// Reads project settings so Spaceboard never suggests cleaning something a project needs.
library;

import 'dart:convert';
import 'dart:io';

import 'fs.dart';

/// What the projects on this computer actually use.
class ProjectUsage {
  int projectCount = 0;
  final List<String> projectNames = [];
  final Set<String> gradleVersions = {};
  final Set<String> ndkVersions = {};
  final Set<String> buildToolsVersions = {};
  final Set<String> fvmPinned = {};
  String? fvmDefault;
  final Set<int> nodeMajors = {};
  int? nvmDefaultMajor;
  final List<String> cocoaPodsGitUsers = [];
}

class UsageParsers {
  static const skipDirs = {
    'node_modules',
    '.git',
    'build',
    'Pods',
    '.dart_tool',
    'DerivedData',
    '.gradle',
    '.build',
    'Library',
    '.Trash',
    'Applications',
    'dist',
    '.next',
    'vendor',
    '.venv',
    'venv',
    '__pycache__',
    '.cache',
    '.npm',
    '.pub-cache',
    'fvm',
    '.nvm',
    '.cargo',
    '.rustup',
    'go',
    '.android',
    'AppData',
    r'$Recycle.Bin',
    'snap',
  };

  static const _bundleExts = {
    'app',
    'xcodeproj',
    'xcworkspace',
    'photoslibrary',
    'framework',
    'bundle',
  };

  /// Walks the project folders and reads Gradle, NDK, Flutter, Node and CocoaPods settings.
  static ProjectUsage scan(
    List<String> roots,
    String home, {
    int maxDepth = 6,
  }) {
    final u = ProjectUsage();
    final seen = <String>{};
    for (final r in roots) {
      _walk(r, 0, maxDepth, u, seen);
    }
    u.fvmDefault = fvmDefault(home);
    u.nvmDefaultMajor = nvmDefaultMajor(home);
    return u;
  }

  static void _walk(
    String dir,
    int depth,
    int maxDepth,
    ProjectUsage u,
    Set<String> seen,
  ) {
    if (depth > maxDepth) return;
    String real;
    try {
      real = Directory(dir).resolveSymbolicLinksSync();
    } catch (_) {
      return;
    }
    if (!seen.add(real)) return;
    final children = FileInfo.children(dir);
    if (children.isEmpty) return;
    final names = {for (final c in children) baseName(c)};
    var isProject = false;
    String at(String rel) => joinPath(dir, rel);

    final wrapper = FileInfo.readText(
      at('gradle/wrapper/gradle-wrapper.properties'),
    );
    if (wrapper != null) {
      final v = gradleVersionFromWrapper(wrapper);
      if (v != null) {
        u.gradleVersions.add(v);
        isProject = true;
      }
    }
    for (final g in [
      'build.gradle',
      'build.gradle.kts',
      'app/build.gradle',
      'app/build.gradle.kts',
    ]) {
      final t = FileInfo.readText(at(g));
      if (t == null) continue;
      isProject = true;
      final n = firstMatch(r'''ndkVersion\s*=?\s*["']([0-9][0-9.]*)["']''', t);
      if (n != null) u.ndkVersions.add(n);
      final b = firstMatch(
        r'''buildToolsVersion\s*=?\s*["']([0-9][0-9.]*)["']''',
        t,
      );
      if (b != null) u.buildToolsVersions.add(b);
    }
    if (names.contains('.fvmrc')) {
      final v = jsonString(FileInfo.readText(at('.fvmrc')), 'flutter');
      if (v != null) {
        u.fvmPinned.add(v);
        isProject = true;
      }
    }
    final fvmConfig = jsonString(
      FileInfo.readText(at('.fvm/fvm_config.json')),
      'flutterSdkVersion',
    );
    if (fvmConfig != null) {
      u.fvmPinned.add(fvmConfig);
      isProject = true;
    }
    for (final f in ['.nvmrc', '.node-version']) {
      if (!names.contains(f)) continue;
      final m = nodeMajor(FileInfo.readText(at(f)) ?? '');
      if (m != null) {
        u.nodeMajors.add(m);
        isProject = true;
      }
    }
    if (names.contains('Podfile')) {
      isProject = true;
      final t = FileInfo.readText(at('Podfile'));
      if (t != null && usesGitSpecs(t)) u.cocoaPodsGitUsers.add(dir);
    }
    const markers = [
      'package.json',
      'pubspec.yaml',
      'Package.swift',
      'Cargo.toml',
      'go.mod',
      'Gemfile',
    ];
    if (markers.any(names.contains) ||
        names.any((n) => n.endsWith('.xcodeproj'))) {
      isProject = true;
    }
    if (isProject) {
      u.projectCount++;
      u.projectNames.add(baseName(dir));
    }

    for (final child in children) {
      final name = baseName(child);
      if (skipDirs.contains(name)) continue;
      if (name.startsWith('.') && name != '.fvm') continue;
      if (!FileSystemEntity.isDirectorySync(child) ||
          FileSystemEntity.isLinkSync(child)) {
        continue;
      }
      if (_bundleExts.contains(extensionOf(child))) continue;
      _walk(child, depth + 1, maxDepth, u, seen);
    }
  }

  /// `distributionUrl=https\://services.gradle.org/distributions/gradle-8.7-bin.zip` → "8.7"
  static String? gradleVersionFromWrapper(String text) =>
      firstMatch(r'gradle-([0-9][0-9A-Za-z.\-]*?)-(?:bin|all)\.zip', text);

  /// "gradle-8.7-bin" → "8.7"
  static String? gradleVersionFromDistFolder(String name) =>
      firstMatch(r'^gradle-(.+?)-(?:bin|all)$', name);

  /// "v18.17.0", "18", "lts/hydrogen" → 18 (lts names can't be resolved offline).
  static int? nodeMajor(String text) {
    final m = firstMatch(r'^v?([0-9]+)', text.trim());
    return m == null ? null : int.tryParse(m);
  }

  static bool usesGitSpecs(String podfile) => podfile.split('\n').any((line) {
    final l = line.trim();
    return !l.startsWith('#') &&
        l.startsWith('source') &&
        l.contains('github.com/CocoaPods/Specs');
  });

  static String? jsonString(String? text, String key) {
    if (text == null) return null;
    try {
      final o = jsonDecode(text);
      if (o is Map && o[key] is String) return o[key] as String;
    } catch (_) {}
    return null;
  }

  static String? fvmDefault(String home) {
    for (final p in ['fvm/default', '.fvm/default']) {
      final t = FileInfo.symlinkTarget(joinPath(home, p));
      if (t != null) return baseName(t);
    }
    return null;
  }

  static int? nvmDefaultMajor(String home) {
    final t = FileInfo.readText(joinPath(home, '.nvm/alias/default'));
    return t == null ? null : nodeMajor(t);
  }

  static String? firstMatch(String pattern, String text) {
    final m = RegExp(pattern, multiLine: true).firstMatch(text);
    if (m == null || m.groupCount < 1) return null;
    return m.group(1);
  }

  /// Compares dotted version strings numerically ("10.2" > "9.9").
  static int compareVersions(String a, String b) {
    final pa = RegExp(r'\d+|\D+')
        .allMatches(a)
        .map((m) => m.group(0)!)
        .toList();
    final pb = RegExp(r'\d+|\D+')
        .allMatches(b)
        .map((m) => m.group(0)!)
        .toList();
    for (var i = 0; i < pa.length && i < pb.length; i++) {
      final na = int.tryParse(pa[i]), nb = int.tryParse(pb[i]);
      final c = (na != null && nb != null)
          ? na.compareTo(nb)
          : pa[i].compareTo(pb[i]);
      if (c != 0) return c;
    }
    return pa.length.compareTo(pb.length);
  }

  static bool versionLess(String a, String b) => compareVersions(a, b) < 0;
}
