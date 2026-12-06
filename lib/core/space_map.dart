/// The Space Map: a measured tree of the home folder, and the squarified treemap layout.
library;

import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'fs.dart';

/// One tile on the Space Map.
class SpaceNode {
  SpaceNode(
    this.name,
    this.path,
    this.size, {
    this.isFolder = false,
    this.isPackage = false,
    List<SpaceNode>? children,
    this.smallItemsCount = 0,
  }) : children = children ?? [] {
    for (final c in this.children) {
      c.parent = this;
    }
  }

  final String name;
  final String? path;
  final int size;
  final bool isFolder;
  final bool isPackage;

  /// "N items too small to show on their own."
  final int smallItemsCount;
  final List<SpaceNode> children;
  SpaceNode? parent;

  List<SpaceNode> get trail {
    final out = <SpaceNode>[this];
    var n = parent;
    while (n != null) {
      out.insert(0, n);
      n = n.parent;
    }
    return out;
  }
}

/// Measures every folder in the home folder. Mapping only reads; it never changes anything.
class SpaceMapper {
  static const keepDepth = 5;
  static const maxChildren = 60;
  static const _packages = {
    'app',
    'photoslibrary',
    'bundle',
    'framework',
    'xcarchive',
    'musiclibrary',
    'tvlibrary',
    'sparsebundle',
  };

  /// Measures the home folder's folders one level down, several isolates at a time, so one big
  /// folder (like Library) is split across workers instead of holding up the whole map.
  static Future<SpaceNode> map(
    String home, {
    void Function(String name)? progress,
  }) async {
    final top = FileInfo.children(home);
    // Each task is one item two levels down (or a top-level file or package).
    final tasks = <(int, String, int)>[];
    final isDir = <bool>[];
    for (final (i, p) in top.indexed) {
      final dir =
          FileSystemEntity.typeSync(p, followLinks: false) ==
              FileSystemEntityType.directory &&
          !_packages.contains(extensionOf(p));
      isDir.add(dir);
      if (dir) {
        for (final c in FileInfo.children(p)) {
          tasks.add((i, c, 2));
        }
      } else {
        tasks.add((i, p, 1));
      }
    }
    // Biggest-looking work first is unknown, so keep the home order but let 8 workers share it.
    final results = List<List<SpaceNode>>.generate(top.length, (_) => []);
    var next = 0;
    Future<void> worker() async {
      while (next < tasks.length) {
        final (i, p, depth) = tasks[next++];
        progress?.call(baseName(top[i]));
        final n = await _measureInIsolate(p, depth);
        if (n != null) results[i].add(n);
      }
    }

    await Future.wait([for (var w = 0; w < 8; w++) worker()]);
    final nodes = <SpaceNode>[
      for (final (i, p) in top.indexed)
        if (isDir[i]) _folder(baseName(p), p, results[i]) else ...results[i],
    ];
    return _folder('Home', home, nodes);
  }

  /// Folders with more entries than this are measured in one batch instead of opened one by one.
  static const _batchAbove = 400;

  static SpaceNode? measure(String path, int depth) {
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    final name = baseName(path);
    if (type == FileSystemEntityType.directory) {
      if (_packages.contains(extensionOf(name))) {
        return SpaceNode(name, path, Sizer.size(path), isPackage: true);
      }
      final kids = FileInfo.children(path);
      if (depth < keepDepth && kids.length <= _batchAbove) {
        return _folder(name, path, [
          for (final c in kids) ?measure(c, depth + 1),
        ]);
      }
      // Deep or crowded folders (caches with thousands of entries): one `du` for all the subfolders.
      final dirs = <String>[], nodes = <SpaceNode>[];
      for (final c in kids) {
        final t = FileSystemEntity.typeSync(c, followLinks: false);
        if (t == FileSystemEntityType.directory) {
          dirs.add(c);
        } else if (t == FileSystemEntityType.file) {
          nodes.add(_file(c));
        }
      }
      final sizes = Sizer.sizesOf(dirs);
      for (final d in dirs) {
        final pkg = _packages.contains(extensionOf(d));
        nodes.add(
          SpaceNode(
            baseName(d),
            d,
            sizes[d] ?? 0,
            isFolder: !pkg,
            isPackage: pkg,
          ),
        );
      }
      return _folder(name, path, nodes);
    }
    if (type == FileSystemEntityType.file) return _file(path);
    return null;
  }

  static SpaceNode _file(String path) {
    var size = Sizer.fileLength(path);
    // Big files may be sparse (virtual disks): ask for the real allocation.
    if (size > 1000000000 && currentOs != Os.windows) {
      size = min(size, Sizer.size(path));
    }
    return SpaceNode(baseName(path), path, size);
  }

  static SpaceNode _folder(String name, String path, List<SpaceNode> children) {
    final total = children.fold<int>(0, (s, c) => s + c.size);
    children.sort((a, b) => b.size.compareTo(a.size));
    final minSize = max((total * 0.002).round(), 1);
    final kept = children
        .take(maxChildren)
        .where((c) => c.size >= minSize)
        .toList();
    final rest = children.skip(kept.length).toList();
    final restSize = rest.fold<int>(0, (s, c) => s + c.size);
    if (restSize > 0) {
      kept.add(
        SpaceNode(
          '${rest.length} small items',
          null,
          restSize,
          smallItemsCount: rest.length,
        ),
      );
    }
    return SpaceNode(name, path, total, isFolder: true, children: kept);
  }
}

class TreeRect {
  const TreeRect(this.x, this.y, this.w, this.h);
  final double x, y, w, h;
  @override
  String toString() => 'TreeRect($x, $y, $w, $h)';
}

/// Squarified treemap layout. [sizes] should be sorted largest first.
List<TreeRect> treemapLayout(List<double> sizes, TreeRect rect) {
  final result = List<TreeRect>.filled(
    sizes.length,
    const TreeRect(0, 0, 0, 0),
  );
  final total = sizes.fold<double>(0, (a, b) => a + b);
  if (total <= 0 || rect.w <= 0 || rect.h <= 0) return result;
  final scale = rect.w * rect.h / total;
  final areas = [for (final s in sizes) s * scale];
  var indices = [for (var i = 0; i < sizes.length; i++) i];
  var r = rect;

  double worst(List<int> row, double side) {
    final s = row.fold<double>(0, (a, i) => a + areas[i]);
    if (s <= 0) return double.infinity;
    final mx = row.map((i) => areas[i]).reduce(max),
        mn = row.map((i) => areas[i]).reduce(min);
    return max(
      side * side * mx / (s * s),
      (s * s) / (side * side * max(mn, 0.0001)),
    );
  }

  while (indices.isNotEmpty) {
    final side = min(r.w, r.h);
    final row = [indices.removeAt(0)];
    while (indices.isNotEmpty &&
        worst([...row, indices.first], side) <= worst(row, side)) {
      row.add(indices.removeAt(0));
    }
    final rowArea = row.fold<double>(0, (a, i) => a + areas[i]);
    if (r.w >= r.h) {
      final colW = rowArea / max(r.h, 0.0001);
      var y = r.y;
      for (final i in row) {
        final h = areas[i] / max(colW, 0.0001);
        result[i] = TreeRect(r.x, y, colW, h);
        y += h;
      }
      r = TreeRect(r.x + colW, r.y, max(r.w - colW, 0), r.h);
    } else {
      final rowH = rowArea / max(r.w, 0.0001);
      var x = r.x;
      for (final i in row) {
        final w = areas[i] / max(rowH, 0.0001);
        result[i] = TreeRect(x, r.y, w, rowH);
        x += w;
      }
      r = TreeRect(r.x, r.y + rowH, r.w, max(r.h - rowH, 0));
    }
  }
  return result;
}

/// Kept apart so the closure sent to the isolate captures only the path.
Future<SpaceNode?> _measureInIsolate(String path, int depth) =>
    Isolate.run(() => SpaceMapper.measure(path, depth));
