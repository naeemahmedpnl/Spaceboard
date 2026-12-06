/// Moves items to the Trash (or removes simulators with simctl) and puts them back.
/// It never empties the Trash.
library;

import 'dart:io';
import 'dart:math';

import 'fs.dart';
import 'models.dart';

/// One cleanup, kept in History so it can be undone.
class CleanupRecord {
  CleanupRecord({
    required this.id,
    required this.date,
    required this.title,
    required this.recipeTitle,
    required this.sizeBytes,
    required this.entries,
    required this.permanent,
    this.restoredAt,
  });

  final String id;
  final DateTime date;
  final String title;
  final String recipeTitle;
  final int sizeBytes;

  /// Original location → where it went in the Trash.
  final List<CleanupEntry> entries;

  /// Removed with Xcode's tool rather than the Trash.
  final bool permanent;
  DateTime? restoredAt;

  bool get canUndo =>
      !permanent && restoredAt == null && entries.any((e) => e.trashed != null);

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'title': title,
    'recipeTitle': recipeTitle,
    'sizeBytes': sizeBytes,
    'entries': [
      for (final e in entries) {'original': e.original, 'trashed': e.trashed},
    ],
    'permanent': permanent,
    'restoredAt': restoredAt?.toIso8601String(),
  };

  static CleanupRecord fromJson(Map<String, dynamic> j) => CleanupRecord(
    id: j['id'] as String,
    date: DateTime.parse(j['date'] as String),
    title: j['title'] as String,
    recipeTitle: j['recipeTitle'] as String? ?? '',
    sizeBytes: (j['sizeBytes'] as num).toInt(),
    entries: [
      for (final e in (j['entries'] as List? ?? const []).cast<Map>())
        CleanupEntry(e['original'] as String, e['trashed'] as String?),
    ],
    permanent: j['permanent'] as bool? ?? false,
    restoredAt: j['restoredAt'] == null
        ? null
        : DateTime.parse(j['restoredAt'] as String),
  );
}

class CleanupEntry {
  const CleanupEntry(this.original, this.trashed);
  final String original;
  final String? trashed;
}

class CleanupFailure {
  const CleanupFailure(this.itemId, this.title, this.path, this.message);
  final String itemId, title, path, message;
}

class CleanupResult {
  final List<CleanupRecord> records = [];
  final List<CleanupFailure> failures = [];
  int get freedBytes => records.fold(0, (s, r) => s + r.sizeBytes);
  int get trashedCount => records.where((r) => !r.permanent).length;
  int get permanentCount => records.where((r) => r.permanent).length;
}

/// Moves one file or folder to the Trash and returns where it ended up (null if unknown).
typedef Trasher = Future<String?> Function(String path);

class Cleaner {
  static final _rand = Random();
  static String newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${_rand.nextInt(1 << 32).toRadixString(36)}';

  static Future<CleanupResult> clean(
    List<CleanItem> items,
    Trasher trash,
  ) async {
    final result = CleanupResult();
    for (final item in items.where((i) => i.isCleanable)) {
      switch (item.method) {
        case ManualCleanup():
          continue;
        case SimctlDeleteDevice(:final udid):
          final r = await Shell.run('/usr/bin/xcrun', [
            'simctl',
            'delete',
            udid,
          ], timeout: const Duration(minutes: 2));
          r.status == 0
              ? result.records.add(_record(item, const [], true))
              : result.failures.add(
                  CleanupFailure(item.id, item.title, udid, r.stderr.trim()),
                );
        case SimctlDeleteRuntime(:final identifier):
          final r = await Shell.run('/usr/bin/xcrun', [
            'simctl',
            'runtime',
            'delete',
            identifier,
          ], timeout: const Duration(minutes: 5));
          r.status == 0
              ? result.records.add(_record(item, const [], true))
              : result.failures.add(
                  CleanupFailure(
                    item.id,
                    item.title,
                    identifier,
                    r.stderr.trim(),
                  ),
                );
        case TrashCleanup():
          final entries = <CleanupEntry>[];
          for (final p in item.paths.where(FileInfo.exists)) {
            try {
              entries.add(CleanupEntry(p, await trash(p)));
            } catch (e) {
              result.failures.add(
                CleanupFailure(item.id, item.title, p, e.toString()),
              );
            }
          }
          if (entries.isNotEmpty) {
            result.records.add(_record(item, entries, false));
          }
      }
    }
    return result;
  }

  static CleanupRecord _record(
    CleanItem item,
    List<CleanupEntry> entries,
    bool permanent,
  ) => CleanupRecord(
    id: newId(),
    date: DateTime.now(),
    title: item.title,
    recipeTitle: item.recipeTitle,
    sizeBytes: item.sizeBytes,
    entries: entries,
    permanent: permanent,
  );

  /// Puts everything from a record back where it was.
  static Future<void> undo(CleanupRecord record) async {
    for (final e in record.entries) {
      final trashed = e.trashed;
      if (trashed == null) continue;
      if (!FileInfo.exists(trashed)) {
        throw CleanerException(
          '${baseName(e.original)} is no longer in the Trash',
        );
      }
      if (FileInfo.exists(e.original)) {
        throw CleanerException('${e.original} already exists again');
      }
      await Directory(dirName(e.original)).create(recursive: true);
      if (FileInfo.isDirectory(trashed)) {
        await Directory(trashed).rename(e.original);
      } else {
        await File(trashed).rename(e.original);
      }
    }
    record.restoredAt = DateTime.now();
  }
}

class CleanerException implements Exception {
  CleanerException(this.message);
  final String message;
  @override
  String toString() => message;
}
