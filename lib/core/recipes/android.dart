import '../fs.dart';
import '../models.dart';
import '../recipe.dart';
import '../usage.dart';

/// Android SDK folder, relative to home, for each OS.
String? androidSdk(ScanContext ctx) => ctx.pick(
  mac: 'Library/Android/sdk',
  windows: 'AppData/Local/Android/Sdk',
  linux: 'Android/Sdk',
);

class AndroidSdkRecipe extends Recipe {
  const AndroidSdkRecipe();
  @override
  String get id => 'android-sdk';
  @override
  String get title => 'Android SDK';
  @override
  RecipeGroup get group => RecipeGroup.android;
  @override
  String get summary =>
      'NDK versions, emulators, system images and build tools.';

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final sdk = androidSdk(ctx)!;
    final items = <CleanItem>[];

    for (final d in ctx.glob('$sdk/ndk/*')) {
      final v = baseName(d);
      final size = Sizer.size(d);
      if (size <= 0) continue;
      final complete = FileInfo.exists(joinPath(d, 'source.properties'));
      final used = ctx.usage.ndkVersions.contains(v);
      items.add(
        item(
          'ndk-$v',
          title: 'NDK $v',
          subtitle: 'Native Development Kit',
          paths: [d],
          size: size,
          safety: complete ? SafetyLevel.redownload : SafetyLevel.safe,
          explanation: 'The Native Development Kit compiles C/C++ code for Android (about 2–3 GB per version). Spaceboard checks every build.gradle to see which versions are used.',
          whenCleaned:
              'Android Studio downloads it again if a project asks for it.',
          reason: !complete
              ? "Incomplete install (no source.properties). It can't be used as is."
              : used
              ? 'A project on this computer uses it. Keep it.'
              : 'No project on this computer asks for this version. Android Studio downloads it again if one does.',
          lastUsed: FileInfo.modified(d),
          inUse: used && complete,
        ),
      );
    }

    // Build tools: keep the newest, flag older ones nothing asks for.
    final tools = ctx.glob('$sdk/build-tools/*')
      ..sort((a, b) => UsageParsers.compareVersions(baseName(a), baseName(b)));
    for (var i = 0; i < tools.length; i++) {
      final d = tools[i], v = baseName(d);
      final newest = i == tools.length - 1;
      final used = ctx.usage.buildToolsVersions.contains(v) || newest;
      final size = Sizer.size(d);
      if (size <= 0) continue;
      items.add(
        item(
          'bt-$v',
          title: 'Build tools $v',
          subtitle: 'build-tools',
          paths: [d],
          size: size,
          safety: SafetyLevel.redownload,
          explanation: 'Build tools package Android apps. Gradle downloads the exact version a project needs on its own, so older versions usually just pile up.',
          whenCleaned: 'Gradle downloads it again if a project needs it.',
          reason: newest
              ? 'Newest installed version.'
              : (used
                    ? 'A project asks for this version.'
                    : 'No project asks for this version.'),
          inUse: used,
        ),
      );
    }

    // Emulators and the system images they use.
    final usedImages = <String>{};
    String? lastAvd;
    DateTime? lastAvdDate;
    final avds = ctx.glob('.android/avd/*.avd');
    for (final a in avds) {
      final cfg = FileInfo.readText(joinPath(a, 'config.ini'));
      final img = cfg == null
          ? null
          : UsageParsers.firstMatch(r'image\.sysdir\.1\s*=\s*(.+)$', cfg);
      if (img != null) {
        usedImages.add(
          img
              .trim()
              .replaceAll(RegExp(r'^[/\\ ]+|[/\\ \r]+$'), '')
              .replaceAll('\\', '/'),
        );
      }
      final m = FileInfo.modified(a);
      if (m != null && (lastAvdDate == null || m.isAfter(lastAvdDate))) {
        lastAvd = a;
        lastAvdDate = m;
      }
    }
    for (final a in avds) {
      final size = Sizer.size(a);
      if (size <= 0) continue;
      final name = baseName(a).replaceAll('.avd', '').replaceAll('_', ' ');
      items.add(
        item(
          'avd-${baseName(a)}',
          title: name,
          subtitle: 'Android Emulator',
          paths: [a],
          size: size,
          safety: SafetyLevel.review,
          explanation: 'Each emulator (AVD) stores its own disk with installed apps, data and snapshots. Deleting one keeps the system image, so you can create it again without a download.',
          whenCleaned: 'The emulator, its apps and data are gone. Create it again from Device Manager.',
          reason: a == lastAvd ? 'Your most recently used emulator.' : null,
          lastUsed: FileInfo.modified(a),
          apps: const ['com.google.android.studio'],
        ),
      );
    }
    final sdkRoot = ctx.path(sdk);
    for (final img in ctx.glob('$sdk/system-images/*/*/*')) {
      final rel = img.substring(sdkRoot.length + 1).replaceAll('\\', '/');
      final size = Sizer.size(img);
      if (size <= 0) continue;
      final used = usedImages.contains(rel);
      items.add(
        item(
          'img-$rel',
          title: rel.replaceFirst('system-images/', ''),
          subtitle: 'System image',
          paths: [img],
          size: size,
          safety: SafetyLevel.redownload,
          explanation: 'A system image is the Android version an emulator boots (about 2 GB each). An image no emulator points to is only needed when you create a new emulator with it.',
          whenCleaned: 'SDK Manager downloads it again if you create an emulator on this version.',
          reason: used ? 'Used by an emulator. Keep it.' : 'No emulator uses it. SDK Manager downloads it again if you create one on this version.',
          inUse: used,
        ),
      );
    }
    return items;
  }
}

class OldAndroidStudioRecipe extends Recipe {
  const OldAndroidStudioRecipe();
  @override
  String get id => 'old-android-studio';
  @override
  String get title => 'Old Android Studio Data';
  @override
  RecipeGroup get group => RecipeGroup.android;
  @override
  String get summary =>
      'Each Android Studio version keeps its own caches, logs and settings folder. Older versions stay behind after an upgrade.';

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final roots = ctx.pick(
      mac: [
        'Library/Application Support/Google',
        'Library/Caches/Google',
        'Library/Logs/Google',
      ],
      windows: ['AppData/Roaming/Google', 'AppData/Local/Google'],
      linux: ['.config/Google', '.cache/Google', '.local/share/Google'],
    )!;
    final byVersion = <String, List<String>>{};
    for (final r in roots) {
      for (final d in ctx.glob('$r/AndroidStudio*')) {
        byVersion
            .putIfAbsent(
              baseName(d).substring('AndroidStudio'.length),
              () => [],
            )
            .add(d);
      }
    }
    if (byVersion.isEmpty) return const [];
    String? installed;
    final v = await Shell.plistValue(
      '/Applications/Android Studio.app/Contents/Info.plist',
      'CFBundleShortVersionString',
    );
    if (v != null) {
      for (final k in byVersion.keys) {
        if (v.startsWith(k) || k.startsWith(v)) installed = k;
      }
    }
    final current =
        installed ??
        (byVersion.keys.toList()..sort(UsageParsers.compareVersions)).last;
    final out = <CleanItem>[];
    byVersion.forEach((ver, paths) {
      final size = Sizer.sizeOfAll(paths);
      if (size < 1000000) return;
      final isCurrent = ver == current;
      out.add(
        item(
          ver,
          title: 'Android Studio $ver',
          subtitle: 'Caches, logs and settings',
          paths: paths,
          size: size,
          safety: isCurrent ? SafetyLevel.review : SafetyLevel.safe,
          whenCleaned: isCurrent
              ? 'Android Studio rebuilds its caches; settings would be reset.'
              : 'Nothing changes for the Android Studio you use.',
          reason: isCurrent
              ? 'Settings of the Android Studio you have installed.'
              : "Belongs to Android Studio $ver, which isn't installed anymore.",
          lastUsed: latest(paths.map(FileInfo.modified)),
          inUse: isCurrent,
          apps: const ['com.google.android.studio'],
        ),
      );
    });
    return out;
  }
}
