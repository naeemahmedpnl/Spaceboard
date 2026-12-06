/// Small JSON files in the app's support folder: history, keep rules, project folders, settings.
library;

import 'dart:convert';
import 'dart:io';

import 'fs.dart';

/// Where Spaceboard keeps its own files on each OS.
String supportDirectory() {
  final home = homeDirectory();
  return switch (currentOs) {
    Os.macos => joinPath(home, 'Library/Application Support/Spaceboard'),
    Os.windows => joinPath(
      Platform.environment['APPDATA'] ?? joinPath(home, 'AppData/Roaming'),
      'Spaceboard',
    ),
    Os.linux => joinPath(
      Platform.environment['XDG_CONFIG_HOME'] ?? joinPath(home, '.config'),
      'spaceboard',
    ),
  };
}

class JsonStore {
  JsonStore(String name, {String? directory})
    : file = File(joinPath(directory ?? supportDirectory(), '$name.json'));
  final File file;

  dynamic load() {
    try {
      return file.existsSync() ? jsonDecode(file.readAsStringSync()) : null;
    } catch (_) {
      return null;
    }
  }

  void save(Object? value) {
    try {
      file.parent.createSync(recursive: true);
      final tmp = File('${file.path}.tmp');
      tmp.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(value));
      tmp.renameSync(file.path);
    } catch (_) {}
  }
}

/// "Always keep this": an item that is never marked to clean, even after a rescan.
class KeepRule {
  KeepRule(this.itemId, this.title, [DateTime? date])
    : date = date ?? DateTime.now();
  final String itemId;
  final String title;
  final DateTime date;

  Map<String, dynamic> toJson() => {
    'itemID': itemId,
    'title': title,
    'date': date.toIso8601String(),
  };
  static KeepRule fromJson(Map<String, dynamic> j) => KeepRule(
    j['itemID'] as String,
    j['title'] as String? ?? '',
    DateTime.tryParse(j['date'] as String? ?? ''),
  );
}
