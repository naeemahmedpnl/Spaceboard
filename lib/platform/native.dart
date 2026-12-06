/// The few things that need the operating system: the Trash, free space, running apps,
/// folder pickers, Finder/Explorer and the menu bar. One implementation per OS.
library;

import 'dart:io';

import 'package:flutter/services.dart';

import '../core/fs.dart';

class DiskInfo {
  const DiskInfo(this.total, this.free);
  final int total, free;
  int get used => (total - free).clamp(0, total);
  double get usedFraction => total <= 0 ? 0 : used / total;
  static const empty = DiskInfo(0, 0);
}

class MenuBarState {
  const MenuBarState({
    required this.visible,
    required this.showFree,
    required this.free,
    required this.total,
    required this.marked,
    required this.scanning,
  });
  final bool visible, showFree, scanning;
  final String free, total, marked;
  Map<String, Object> toMap() => {
    'visible': visible,
    'showFree': showFree,
    'free': free,
    'total': total,
    'marked': marked,
    'scanning': scanning,
  };
}

abstract class NativeServices {
  static NativeServices forThisOs() => switch (currentOs) {
    Os.macos => MacNative(),
    Os.windows => WindowsNative(),
    Os.linux => LinuxNative(),
  };

  /// What the Trash is called here.
  String get trashName;

  /// Name of the file manager ("Finder").
  String get fileManagerName;

  /// Whether items that went to the Trash can be put back by Spaceboard.
  bool get canUndo => true;

  /// Moves a file or folder to the Trash. Returns where it ended up, if known.
  Future<String?> trash(String path);
  Future<DiskInfo> disk();

  /// Names of the running apps among these ids (bundle ids on macOS).
  Future<List<String>> runningApps(List<String> ids) async => const [];
  Future<List<String>> pickFolders(String message);
  Future<void> reveal(List<String> paths);
  Future<void> openTrash();

  /// Only macOS asks for Full Disk Access.
  bool get needsFullDiskAccess => false;
  bool hasFullDiskAccess() => true;
  Future<void> openFullDiskAccessSettings() async {}

  bool get hasMenuBar => false;
  Future<void> updateMenuBar(MenuBarState state) async {}

  /// Called when the menu bar item asks for "open", "scan" or "settings".
  void Function(String action)? onMenuAction;
}

class MacNative extends NativeServices {
  MacNative() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'menuAction') {
        onMenuAction?.call(call.arguments as String);
      }
      return null;
    });
  }

  static const _channel = MethodChannel('spaceboard/native');

  @override
  String get trashName => 'Trash';
  @override
  String get fileManagerName => 'Finder';
  @override
  bool get needsFullDiskAccess => true;
  @override
  bool get hasMenuBar => true;

  @override
  Future<String?> trash(String path) =>
      _channel.invokeMethod<String>('trash', {'path': path});

  @override
  Future<DiskInfo> disk() async {
    final m = await _channel.invokeMapMethod<String, dynamic>('disk');
    return DiskInfo(
      (m?['total'] as num?)?.toInt() ?? 0,
      (m?['free'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<List<String>> runningApps(List<String> ids) async => ids.isEmpty
      ? const []
      : (await _channel.invokeListMethod<String>('runningApps', {
              'ids': ids,
            })) ??
            const [];

  @override
  Future<List<String>> pickFolders(String message) async =>
      (await _channel.invokeListMethod<String>('pickFolders', {
        'message': message,
      })) ??
      const [];

  @override
  Future<void> reveal(List<String> paths) =>
      _channel.invokeMethod('reveal', {'paths': paths});

  @override
  Future<void> openTrash() => _channel.invokeMethod('open', {
    'url': joinPath(homeDirectory(), '.Trash'),
  });

  /// Spaceboard can read the TCC database or Safari's folder only with Full Disk Access.
  @override
  bool hasFullDiskAccess() {
    final home = homeDirectory();
    try {
      File(joinPath(home, 'Library/Application Support/com.apple.TCC/TCC.db'))
          .openSync()
          .closeSync();
      return true;
    } catch (_) {}
    try {
      Directory(joinPath(home, 'Library/Safari')).listSync();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> openFullDiskAccessSettings() => _channel.invokeMethod('open', {
    'url': 'x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles',
  });

  @override
  Future<void> updateMenuBar(MenuBarState state) =>
      _channel.invokeMethod('menuBar', state.toMap());
}

class WindowsNative extends NativeServices {
  @override
  String get trashName => 'Recycle Bin';
  @override
  String get fileManagerName => 'File Explorer';

  /// Items in the Recycle Bin are restored from Explorer, not by Spaceboard.
  @override
  bool get canUndo => false;

  Future<ProcessResult> _ps(String script) => Process.run('powershell', [
    '-NoProfile',
    '-NonInteractive',
    '-Command',
    script,
  ]);

  static String _quote(String s) => "'${s.replaceAll("'", "''")}'";

  @override
  Future<String?> trash(String path) async {
    final kind = FileInfo.isDirectory(path) ? 'DeleteDirectory' : 'DeleteFile';
    final r = await _ps(
      'Add-Type -AssemblyName Microsoft.VisualBasic; '
      "[Microsoft.VisualBasic.FileIO.FileSystem]::$kind(${_quote(path)}, 'OnlyErrorDialogs', 'SendToRecycleBin')",
    );
    if (r.exitCode != 0) throw Exception((r.stderr as String).trim());
    return null;
  }

  @override
  Future<DiskInfo> disk() async {
    final drive = homeDirectory().substring(0, 1);
    final r = await _ps(
      '\$d = Get-PSDrive ${_quote(drive)}; "\$(\$d.Used) \$(\$d.Free)"',
    );
    final parts = (r.stdout as String).trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return DiskInfo.empty;
    final used = int.tryParse(parts[0]) ?? 0,
        free = int.tryParse(parts[1]) ?? 0;
    return DiskInfo(used + free, free);
  }

  @override
  Future<List<String>> pickFolders(String message) async {
    final r = await _ps(
      'Add-Type -AssemblyName System.Windows.Forms; '
      '\$f = New-Object System.Windows.Forms.FolderBrowserDialog; \$f.Description = ${_quote(message)}; '
      'if (\$f.ShowDialog() -eq "OK") { \$f.SelectedPath }',
    );
    final p = (r.stdout as String).trim();
    return p.isEmpty ? const [] : [p];
  }

  @override
  Future<void> reveal(List<String> paths) async {
    final p = paths.where(FileInfo.exists).firstOrNull;
    if (p != null) await Process.run('explorer', ['/select,', p]);
  }

  @override
  Future<void> openTrash() =>
      Process.run('explorer', ['shell:RecycleBinFolder']);
}

class LinuxNative extends NativeServices {
  @override
  String get trashName => 'Trash';
  @override
  String get fileManagerName => 'Files';

  String get _trashDir => joinPath(
    Platform.environment['XDG_DATA_HOME'] ??
        joinPath(homeDirectory(), '.local/share'),
    'Trash',
  );

  @override
  Future<String?> trash(String path) async {
    final r = await Process.run('gio', ['trash', path]);
    if (r.exitCode != 0) throw Exception((r.stderr as String).trim());
    // Find which name it got in the Trash from the .trashinfo that points back to it.
    final info = Directory(joinPath(_trashDir, 'info'));
    String? best;
    DateTime? bestDate;
    final encoded = Uri.file(path).path;
    for (final f
        in info.existsSync()
            ? info.listSync().whereType<File>()
            : const <File>[]) {
      final text = FileInfo.readText(f.path, limit: 8000) ?? '';
      if (!text.contains('Path=$encoded') && !text.contains('Path=$path')) {
        continue;
      }
      final m = f.statSync().modified;
      if (bestDate == null || m.isAfter(bestDate)) {
        bestDate = m;
        best = baseName(f.path).replaceFirst(RegExp(r'\.trashinfo$'), '');
      }
    }
    return best == null ? null : joinPath(_trashDir, 'files/$best');
  }

  @override
  Future<DiskInfo> disk() async {
    final r = await Process.run('df', ['-k', '-P', homeDirectory()]);
    final lines = (r.stdout as String).trim().split('\n');
    if (lines.length < 2) return DiskInfo.empty;
    final cols = lines.last.split(RegExp(r'\s+'));
    if (cols.length < 4) return DiskInfo.empty;
    return DiskInfo(
      (int.tryParse(cols[1]) ?? 0) * 1024,
      (int.tryParse(cols[3]) ?? 0) * 1024,
    );
  }

  @override
  Future<List<String>> pickFolders(String message) async {
    try {
      final r = await Process.run('zenity', [
        '--file-selection',
        '--directory',
        '--multiple',
        '--separator=\n',
        '--title=$message',
      ]);
      return (r.stdout as String)
          .trim()
          .split('\n')
          .where((s) => s.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> reveal(List<String> paths) async {
    final p = paths.where(FileInfo.exists).firstOrNull;
    if (p == null) return;
    final r = await Process.run('dbus-send', [
      '--session',
      '--dest=org.freedesktop.FileManager1',
      '--type=method_call',
      '/org/freedesktop/FileManager1',
      'org.freedesktop.FileManager1.ShowItems',
      'array:string:${Uri.file(p)}',
      'string:',
    ]);
    if (r.exitCode != 0) await Process.run('xdg-open', [dirName(p)]);
  }

  @override
  Future<void> openTrash() => Process.run('gio', ['open', 'trash:///']);
}
