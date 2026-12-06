import 'dart:convert';

import '../fs.dart';
import '../models.dart';
import '../recipe.dart';
import '../usage.dart';
import 'system.dart' show shortDate;

const _xcode = ['com.apple.dt.Xcode'];

abstract class _MacRecipe extends Recipe {
  const _MacRecipe();
  @override
  Set<Os> get platforms => const {Os.macos};
  @override
  RecipeGroup get group => RecipeGroup.xcode;
}

class DerivedDataRecipe extends _MacRecipe {
  const DerivedDataRecipe();
  @override
  String get id => 'derived-data';
  @override
  String get title => 'Build products and index';
  @override
  String get summary =>
      'Xcode keeps build products and the code index for every project here. It rebuilds them on the next build. Swift packages inside are kept, so nothing is downloaded again.';

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final out = <CleanItem>[];
    for (final dir in ctx.glob('Library/Developer/Xcode/DerivedData/*')) {
      if (!FileInfo.isDirectory(dir)) continue;
      final parts = FileInfo.children(dir)
          .where((p) => baseName(p) != 'SourcePackages')
          .toList();
      final size = Sizer.sizeOfAll(parts);
      if (size < 1000000) continue;
      var name = baseName(dir);
      final dash = name.lastIndexOf('-');
      if (dash > 0) name = name.substring(0, dash);
      out.add(
        item(
          baseName(dir),
          title: name,
          subtitle: 'Build products and index',
          paths: parts,
          size: size,
          safety: SafetyLevel.safe,
          whenCleaned: 'Xcode rebuilds this locally on the next build. No internet needed.',
          lastUsed: FileInfo.modified(dir),
          apps: _xcode,
        ),
      );
    }
    return out;
  }
}

class ArchivesRecipe extends _MacRecipe {
  const ArchivesRecipe();
  @override
  String get id => 'xcode-archives';
  @override
  String get title => 'Archives';
  @override
  String get summary =>
      "Every time you archive an app, Xcode stores the build and its debug symbols here. You need them to read crash reports for that version. They can't be rebuilt exactly.";

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final sixMonths = ctx.now.subtract(const Duration(days: 182));
    final out = <CleanItem>[];
    for (final a in ctx.glob(
      'Library/Developer/Xcode/Archives/*/*.xcarchive',
    )) {
      final size = Sizer.size(a);
      if (size <= 0) continue;
      final info = joinPath(a, 'Info.plist');
      final name =
          await Shell.plistValue(info, 'Name') ??
          baseName(a).replaceAll('.xcarchive', '');
      final dateText = await Shell.plistValue(info, 'CreationDate');
      final date =
          (dateText != null ? DateTime.tryParse(dateText) : null) ??
          FileInfo.modified(a);
      final version = await Shell.plistValue(
        info,
        'ApplicationProperties.CFBundleShortVersionString',
      );
      final recent = date != null && date.isAfter(sixMonths);
      out.add(
        item(
          a,
          title: version == null ? name : '$name $version',
          subtitle: date == null ? '' : shortDate(date),
          paths: [a],
          size: size,
          safety: SafetyLevel.review,
          whenCleaned:
              'Crash reports for this build can no longer be symbolicated.',
          reason: recent
              ? 'Made in the last 6 months. Keep it to read crash reports for this release.'
              : 'Older than 6 months. Keep it only if this version is still live and you read its crash reports.',
          lastUsed: date,
        ),
      );
    }
    return out;
  }
}

class DeviceSupportRecipe extends _MacRecipe {
  const DeviceSupportRecipe();
  @override
  String get id => 'device-support';
  @override
  String get title => 'Device support files';
  @override
  String get summary =>
      'When you plug in an iPhone, Xcode copies debug symbols for its iOS version here. Old versions stay behind after the phone updates. Xcode copies them again from the phone if needed.';

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final out = <CleanItem>[];
    for (final os in ['iOS', 'watchOS', 'tvOS', 'visionOS']) {
      for (final d in ctx.glob('Library/Developer/Xcode/$os DeviceSupport/*')) {
        final size = Sizer.size(d);
        if (size < 1000000) continue;
        out.add(
          item(
            d,
            title: '$os ${baseName(d)}',
            subtitle: '$os DeviceSupport',
            paths: [d],
            size: size,
            safety: SafetyLevel.redownload,
            whenCleaned: 'If a device on this version is plugged in again, Xcode copies these back from it (no internet, a few minutes).',
            lastUsed: FileInfo.modified(d),
          ),
        );
      }
    }
    return out;
  }
}

/// "com.apple.CoreSimulator.SimRuntime.iOS-18-3" → "iOS 18.3"
String runtimeName(String id) {
  final last = id.split('.').last;
  final parts = last.split('-');
  return parts.length < 2 ? last : '${parts.first} ${parts.skip(1).join('.')}';
}

class SimulatorDevicesRecipe extends _MacRecipe {
  const SimulatorDevicesRecipe();
  @override
  String get id => 'simulator-devices';
  @override
  String get title => 'Simulators';
  @override
  String get summary =>
      "Each simulator keeps the apps you installed on it, their data and caches. Simulators whose iOS version was removed can't start anymore and are pure leftovers.";

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    if (!ctx.exists('Library/Developer/CoreSimulator/Devices')) return const [];
    final r = await Shell.run('/usr/bin/xcrun', [
      'simctl',
      'list',
      'devices',
      '-j',
    ], timeout: const Duration(seconds: 30));
    if (r.status != 0) return const [];
    Map byRuntime;
    try {
      byRuntime = (jsonDecode(r.stdout) as Map)['devices'] as Map;
    } catch (_) {
      return const [];
    }
    final twoWeeks = ctx.now.subtract(const Duration(days: 14));
    final out = <CleanItem>[];
    for (final MapEntry(key: runtime, value: devices) in byRuntime.entries) {
      for (final d in (devices as List).cast<Map>()) {
        final udid = d['udid'] as String?, name = d['name'] as String?;
        if (udid == null || name == null) continue;
        final dataPath = d['dataPath'] is String
            ? dirName(d['dataPath'] as String)
            : ctx.path('Library/Developer/CoreSimulator/Devices/$udid');
        final size =
            (d['dataPathSize'] as num?)?.toInt() ?? Sizer.size(dataPath);
        if (size < 1000000) continue;
        final available = d['isAvailable'] as bool? ?? true;
        final booted = d['state'] == 'Booted';
        final lastBooted =
            (d['lastBootedAt'] is String
                ? DateTime.tryParse(d['lastBootedAt'] as String)
                : null) ??
            FileInfo.modified(dataPath);
        final recent = lastBooted != null && lastBooted.isAfter(twoWeeks);
        final (safety, reason) = !available
            ? (
                SafetyLevel.safe,
                "Its iOS runtime is gone, so it can't start anymore.",
              )
            : booted
            ? (SafetyLevel.review, 'Running right now.')
            : recent
            ? (SafetyLevel.review, 'Used in the last two weeks.')
            : (
                SafetyLevel.review,
                "Holds the test apps you installed and their data. Deleting removes it from Xcode's device list.",
              );
        out.add(
          item(
            udid,
            title: name,
            subtitle: runtimeName(runtime as String),
            paths: [dataPath],
            size: size,
            safety: safety,
            whenCleaned: "Removed with Xcode's own tool (xcrun simctl). This can't be undone.",
            reason: reason,
            method: SimctlDeleteDevice(udid),
            lastUsed: lastBooted,
            inUse: booted,
            apps: const ['com.apple.iphonesimulator'],
          ),
        );
      }
    }
    return out;
  }
}

class SimulatorRuntimesRecipe extends _MacRecipe {
  const SimulatorRuntimesRecipe();
  @override
  String get id => 'simulator-runtimes';
  @override
  String get title => 'Simulator Runtimes';
  @override
  String get summary =>
      'A runtime is a whole copy of iOS (about 8 GB) that simulators boot from. Xcode can download any runtime again from Settings › Components.';

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final r = await Shell.run('/usr/bin/xcrun', [
      'simctl',
      'runtime',
      'list',
      '-j',
    ], timeout: const Duration(seconds: 30));
    if (r.status != 0) return const [];
    Map json;
    try {
      json = jsonDecode(r.stdout) as Map;
    } catch (_) {
      return const [];
    }
    final runtimes =
        <
          ({
            String id,
            String platform,
            String version,
            int size,
            DateTime? lastUsed,
            bool deletable,
          })
        >[];
    for (final v in json.values) {
      if (v is! Map || v['identifier'] is! String) continue;
      final rid =
          (v['runtimeIdentifier'] as String?) ?? v['identifier'] as String;
      runtimes.add((
        id: v['identifier'] as String,
        platform: rid.split('.').last.split('-').first,
        version: (v['version'] as String?) ?? '',
        size: (v['sizeBytes'] as num?)?.toInt() ?? 0,
        lastUsed: v['lastUsedAt'] is String
            ? DateTime.tryParse(v['lastUsedAt'] as String)
            : null,
        deletable: (v['deletable'] as bool?) ?? true,
      ));
    }
    final newest = <String, String>{};
    final newestVersion = <String, String>{};
    for (final rt in runtimes) {
      final cur = newestVersion[rt.platform];
      if (cur == null || UsageParsers.versionLess(cur, rt.version)) {
        newestVersion[rt.platform] = rt.version;
        newest[rt.platform] = rt.id;
      }
    }
    return [
      for (final rt in runtimes.where((r) => r.size > 0 && r.deletable))
        item(
          rt.id,
          title: '${rt.platform} ${rt.version}',
          subtitle: 'Simulator runtime',
          paths: const [],
          size: rt.size,
          safety: newest[rt.platform] == rt.id
              ? SafetyLevel.review
              : SafetyLevel.redownload,
          whenCleaned: "Removed with Xcode's own tool. Xcode can download it again from Settings › Components.",
          reason: newest[rt.platform] == rt.id
              ? 'The newest runtime for this platform. Xcode uses it by default.'
              : 'A newer runtime is installed. Xcode can download this one again if you need to test on it.',
          method: SimctlDeleteRuntime(rt.id),
          lastUsed: rt.lastUsed,
          inUse: newest[rt.platform] == rt.id,
        ),
    ];
  }
}
