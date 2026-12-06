/// File-system helpers: measuring, listing, glob patterns and running tools.
/// Everything here only reads; nothing changes files.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

enum Os { macos, windows, linux }

Os get currentOs => Platform.isMacOS
    ? Os.macos
    : Platform.isWindows
    ? Os.windows
    : Os.linux;

final String sep = Platform.pathSeparator;

String joinPath(String a, String b) {
  if (b.isEmpty) return a;
  if (a.endsWith('/') || a.endsWith(sep)) return '$a$b';
  return '$a$sep${b.replaceAll('/', sep)}';
}

String baseName(String path) {
  final p = path.endsWith(sep) ? path.substring(0, path.length - 1) : path;
  final i = p.lastIndexOf(sep);
  return i < 0 ? p : p.substring(i + 1);
}

String dirName(String path) {
  final i = path.lastIndexOf(sep);
  return i <= 0 ? path : path.substring(0, i);
}

String extensionOf(String path) {
  final n = baseName(path);
  final i = n.lastIndexOf('.');
  return i <= 0 ? '' : n.substring(i + 1).toLowerCase();
}

String homeDirectory() =>
    Platform.environment['HOME'] ??
    Platform.environment['USERPROFILE'] ??
    Directory.current.path;

/// Measures how much disk space files and folders take.
///
/// On macOS and Linux it asks `du`, which counts allocated blocks (so sparse files and
/// clones are not over-counted) and is much faster than walking in Dart. On Windows it walks.
class Sizer {
  static int size(String path) => sizeOfAll([path]);

  /// Sizes of several paths at once, keyed by path. One `du` call per 200 paths.
  static Map<String, int> sizesOf(List<String> paths) {
    final out = <String, int>{};
    if (paths.isEmpty) return out;
    if (currentOs == Os.windows) {
      for (final p in paths) {
        out[p] = _walk(p);
      }
      return out;
    }
    for (var i = 0; i < paths.length; i += 200) {
      final chunk = paths.sublist(
        i,
        i + 200 > paths.length ? paths.length : i + 200,
      );
      final r = Process.runSync('du', ['-sk', ...chunk], stdoutEncoding: utf8);
      for (final line in (r.stdout as String).split('\n')) {
        final tab = line.indexOf('\t');
        if (tab > 0) {
          out[line.substring(tab + 1)] =
              (int.tryParse(line.substring(0, tab).trim()) ?? 0) * 1024;
        }
      }
    }
    return out;
  }

  static int sizeOfAll(List<String> paths) {
    final existing = paths
        .where(
          (p) =>
              FileSystemEntity.typeSync(p, followLinks: false) !=
              FileSystemEntityType.notFound,
        )
        .toList();
    if (existing.isEmpty) return 0;
    if (currentOs == Os.windows) {
      return existing.fold(0, (s, p) => s + _walk(p));
    }
    var total = 0;
    // Keep each command line reasonably short.
    for (var i = 0; i < existing.length; i += 200) {
      final chunk = existing.sublist(
        i,
        i + 200 > existing.length ? existing.length : i + 200,
      );
      final r = Process.runSync('du', ['-sk', ...chunk], stdoutEncoding: utf8);
      for (final line in (r.stdout as String).split('\n')) {
        final tab = line.indexOf('\t');
        if (tab > 0) {
          total += (int.tryParse(line.substring(0, tab).trim()) ?? 0) * 1024;
        }
      }
    }
    return total;
  }

  static int _walk(String path) {
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    if (type == FileSystemEntityType.file) return File(path).lengthSync();
    if (type != FileSystemEntityType.directory) return 0;
    var total = 0;
    try {
      for (final e in Directory(
        path,
      ).listSync(recursive: true, followLinks: false)) {
        if (e is File) {
          try {
            total += e.lengthSync();
          } catch (_) {}
        }
      }
    } catch (_) {}
    return total;
  }

  /// Logical size of one file (what the bytes say, not the blocks).
  static int fileLength(String path) {
    try {
      return File(path).lengthSync();
    } catch (_) {
      return 0;
    }
  }
}

class FileInfo {
  static bool exists(String p) =>
      FileSystemEntity.typeSync(p, followLinks: false) !=
      FileSystemEntityType.notFound;
  static bool isDirectory(String p) => FileSystemEntity.isDirectorySync(p);
  static bool isFile(String p) => FileSystemEntity.isFileSync(p);

  static DateTime? modified(String p) {
    try {
      final s = FileStat.statSync(p);
      return s.type == FileSystemEntityType.notFound ? null : s.modified;
    } catch (_) {
      return null;
    }
  }

  /// The later of last opened and last modified.
  static DateTime? lastUsed(String p) {
    try {
      final s = FileStat.statSync(p);
      if (s.type == FileSystemEntityType.notFound) return null;
      return s.accessed.isAfter(s.modified) ? s.accessed : s.modified;
    } catch (_) {
      return null;
    }
  }

  static List<String> children(String dir) {
    try {
      return Directory(dir)
          .listSync(followLinks: false)
          .map((e) => e.path)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static String? readText(String path, {int limit = 512000}) {
    try {
      final f = File(path);
      if (!f.existsSync()) return null;
      final raf = f.openSync();
      try {
        final bytes = raf.readSync(limit);
        return utf8.decode(bytes, allowMalformed: true);
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return null;
    }
  }

  static String? symlinkTarget(String path) {
    try {
      return Link(path).targetSync();
    } catch (_) {
      return null;
    }
  }
}

/// Expands simple patterns (`*`, `?`, `[0-9]`) one path component at a time.
/// Like the shell, a wildcard never matches a hidden name (one starting with a dot).
class Glob {
  static List<String> expand(String pattern, String root) {
    var current = [root];
    for (final comp in pattern.split('/')) {
      if (comp.isEmpty) continue;
      final next = <String>[];
      final wild =
          comp.contains('*') || comp.contains('?') || comp.contains('[');
      for (final base in current) {
        if (wild) {
          final re = _toRegExp(comp);
          for (final child in FileInfo.children(base)) {
            final name = baseName(child);
            if (name.startsWith('.') && !comp.startsWith('.')) continue;
            if (re.hasMatch(name)) next.add(child);
          }
        } else {
          final p = joinPath(base, comp);
          if (FileInfo.exists(p)) next.add(p);
        }
      }
      next.sort();
      current = next;
      if (current.isEmpty) break;
    }
    return current;
  }

  static final _cache = <String, RegExp>{};
  static RegExp _toRegExp(String comp) => _cache.putIfAbsent(comp, () {
    final b = StringBuffer('^');
    for (var i = 0; i < comp.length; i++) {
      final c = comp[i];
      if (c == '*') {
        b.write('.*');
      } else if (c == '?') {
        b.write('.');
      } else if (c == '[') {
        final end = comp.indexOf(']', i);
        if (end > i) {
          b.write(comp.substring(i, end + 1));
          i = end;
        } else {
          b.write(r'\[');
        }
      } else {
        b.write(RegExp.escape(c));
      }
    }
    b.write(r'$');
    return RegExp(b.toString());
  });
}

class ShellOutput {
  const ShellOutput(this.status, this.stdout, this.stderr);
  final int status;
  final String stdout;
  final String stderr;
}

/// Runs a command and returns its output, giving up after [timeout].
class Shell {
  static Future<ShellOutput> run(
    String exe,
    List<String> args, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    try {
      final p = await Process.start(exe, args);
      final out = p.stdout.transform(utf8.decoder).join();
      final err = p.stderr.transform(utf8.decoder).join();
      final code = await p.exitCode.timeout(
        timeout,
        onTimeout: () {
          p.kill();
          return -1;
        },
      );
      return ShellOutput(code, await out, await err);
    } catch (e) {
      return ShellOutput(-1, '', e.toString());
    }
  }

  /// Reads one value from a macOS property list (binary or XML). Dates come back as ISO text.
  static Future<String?> plistValue(String plist, String keyPath) async {
    if (currentOs != Os.macos || !FileInfo.exists(plist)) return null;
    final r = await run('/usr/bin/plutil', [
      '-extract',
      keyPath,
      'raw',
      '-o',
      '-',
      plist,
    ], timeout: const Duration(seconds: 10));
    if (r.status != 0) return null;
    final v = r.stdout.trim();
    return v.isEmpty ? null : v;
  }
}
