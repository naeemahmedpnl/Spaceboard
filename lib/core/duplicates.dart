/// Finds files that are byte-for-byte identical in the personal folders.
/// Never looks inside code projects or packages, where every file belongs to its project.
library;

import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

import 'fs.dart';
import 'models.dart';
import 'recipes/large.dart' show walkFiles;
import 'usage.dart';

class DuplicateFile {
  const DuplicateFile(this.path, this.size, this.modified);
  final String path;
  final int size;
  final DateTime? modified;
  int get depth => path.split(sep).length;
}

class DuplicateSet {
  DuplicateSet(this.hash, this.size, this.files);
  final String hash;
  final int size;
  final List<DuplicateFile> files;

  /// Space freed by keeping one copy.
  int get extraBytes => size * (files.length - 1).clamp(0, 1 << 30);
}

enum KeepStrategy {
  leastNested('Least nested folder'),
  oldest('Oldest copy'),
  newest('Newest copy');

  const KeepStrategy(this.title);
  final String title;

  DuplicateFile keeper(DuplicateSet set) {
    final files = [...set.files];
    switch (this) {
      case KeepStrategy.leastNested:
        files.sort(
          (a, b) => a.depth != b.depth
              ? a.depth.compareTo(b.depth)
              : a.path.compareTo(b.path),
        );
      case KeepStrategy.oldest:
        files.sort(
          (a, b) => (a.modified ?? DateTime(9999)).compareTo(
            b.modified ?? DateTime(9999),
          ),
        );
      case KeepStrategy.newest:
        files.sort(
          (a, b) =>
              (b.modified ?? DateTime(0)).compareTo(a.modified ?? DateTime(0)),
        );
    }
    return files.first;
  }
}

/// A cleanable item for one duplicate copy, so it goes through Review and History like everything else.
CleanItem duplicateItem(DuplicateFile file, DuplicateFile? keeper) => CleanItem(
  recipeId: 'duplicates',
  recipeTitle: 'Exact Duplicates',
  group: RecipeGroup.large,
  key: file.path,
  title: baseName(file.path),
  subtitle: dirName(file.path),
  paths: [file.path],
  sizeBytes: file.size,
  safety: SafetyLevel.review,
  explanation: 'Files that are byte-for-byte identical to another file in your personal folders. Spaceboard always keeps at least one copy of each.',
  whenCleaned: 'Moved to the Trash. You can undo this from History.',
  reason: keeper == null
      ? null
      : 'An identical copy stays at ${keeper.path}, which is kept.',
);

class DuplicateFinder {
  static List<String> folders(Os os) => [
    'Downloads',
    'Desktop',
    'Documents',
    'Pictures',
    os == Os.macos ? 'Movies' : 'Videos',
    'Music',
  ];
  static const projectMarkers = {
    '.git',
    'package.json',
    'Podfile',
    'pubspec.yaml',
    'build.gradle',
    'Package.swift',
    'Cargo.toml',
    'go.mod',
    'index.html',
    'Gemfile',
    'Makefile',
  };

  static Future<List<DuplicateSet>> find(String home, {int minSize = 1000000}) {
    final os = currentOs;
    return Isolate.run(() => _find(home, os, minSize));
  }

  static List<DuplicateSet> _find(String home, Os os, int minSize) {
    final bySize = <int, List<DuplicateFile>>{};
    for (final f in folders(os)) {
      walkFiles(
        joinPath(home, f),
        40,
        (file, stat) {
          if (stat.size < minSize) return;
          bySize
              .putIfAbsent(stat.size, () => [])
              .add(DuplicateFile(file.path, stat.size, stat.modified));
        },
        skip: UsageParsers.skipDirs,
        prune: isProject,
      );
    }
    final sets = <DuplicateSet>[];
    for (final MapEntry(key: size, value: files) in bySize.entries) {
      if (files.length < 2) continue;
      // Quick pass on the first 64 KB, then a full hash for files that still match.
      final byHead = <String, List<DuplicateFile>>{};
      for (final f in files) {
        final h = hashFile(f.path, limit: 65536);
        if (h != null) byHead.putIfAbsent(h, () => []).add(f);
      }
      for (final group in byHead.values.where((g) => g.length > 1)) {
        final byFull = <String, List<DuplicateFile>>{};
        for (final f in group) {
          final h = size <= 65536
              ? hashFile(f.path, limit: 65536)
              : hashFile(f.path);
          if (h != null) byFull.putIfAbsent(h, () => []).add(f);
        }
        byFull.forEach((h, same) {
          if (same.length > 1) {
            sets.add(
              DuplicateSet(
                h,
                size,
                same..sort((a, b) => a.path.compareTo(b.path)),
              ),
            );
          }
        });
      }
    }
    return sets..sort((a, b) => b.extraBytes.compareTo(a.extraBytes));
  }

  static bool isProject(String dir) {
    final names = FileInfo.children(dir).map(baseName);
    return names.any(
      (n) => projectMarkers.contains(n) || n.endsWith('.xcodeproj'),
    );
  }

  static String? hashFile(String path, {int? limit}) {
    RandomAccessFile? raf;
    try {
      raf = File(path).openSync();
      final out = _DigestSink();
      final input = sha256.startChunkedConversion(out);
      var read = 0;
      while (true) {
        final chunk = raf.readSync(1 << 20);
        if (chunk.isEmpty) break;
        input.add(chunk);
        read += chunk.length;
        if (limit != null && read >= limit) break;
      }
      input.close();
      return out.value.toString();
    } catch (_) {
      return null;
    } finally {
      raf?.closeSync();
    }
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
