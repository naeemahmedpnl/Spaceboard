import '../fs.dart';
import '../models.dart';
import '../recipe.dart';
import '../usage.dart';

class GradleDistributionsRecipe extends Recipe {
  const GradleDistributionsRecipe();
  @override
  String get id => 'gradle-dists';
  @override
  String get title => 'Gradle Distributions';
  @override
  RecipeGroup get group => RecipeGroup.gradle;
  @override
  String get summary =>
      "Each project's gradle-wrapper.properties names a Gradle version, and the wrapper downloads it here. Versions no project names anymore are leftovers.";

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final out = <CleanItem>[];
    for (final d in ctx.glob('.gradle/wrapper/dists/gradle-*')) {
      final version = UsageParsers.gradleVersionFromDistFolder(baseName(d));
      if (version == null) continue;
      final size = Sizer.size(d);
      if (size <= 0) continue;
      final complete = ctx
          .glob('.gradle/wrapper/dists/${baseName(d)}/*/*.ok')
          .isNotEmpty;
      final used = ctx.usage.gradleVersions.contains(version);
      final (safety, reason) = !complete
          ? (
              SafetyLevel.safe,
              "Incomplete download. Gradle can't use it as is.",
            )
          : used
          ? (
              SafetyLevel.redownload,
              'A project or tool on this computer uses it. Keep it.',
            )
          : (
              SafetyLevel.redownload,
              "No project's wrapper asks for this version. It is downloaded again only if one does.",
            );
      out.add(
        item(
          baseName(d),
          title: 'Gradle $version',
          subtitle: baseName(d),
          paths: [d],
          size: size,
          safety: safety,
          whenCleaned: 'Gradle downloads it again automatically if a project still needs it.',
          reason: reason,
          lastUsed: FileInfo.modified(d),
          inUse: used && complete,
        ),
      );
    }
    return out;
  }
}

class GradleCachesRecipe extends Recipe {
  const GradleCachesRecipe();
  @override
  String get id => 'gradle-caches';
  @override
  String get title => 'Gradle caches';
  @override
  RecipeGroup get group => RecipeGroup.gradle;
  @override
  String get summary =>
      'Every Gradle version keeps its own compiled build scripts and transformed libraries in ~/.gradle/caches/<version>. They are rebuilt locally from the downloaded libraries, so no internet is needed.';

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final out = <CleanItem>[];
    for (final d in ctx.glob('.gradle/caches/[0-9]*')) {
      final version = baseName(d);
      final size = Sizer.size(d);
      if (size < 1000000) continue;
      final used = ctx.usage.gradleVersions.contains(version);
      out.add(
        item(
          version,
          title: 'Gradle $version caches',
          subtitle: '~/.gradle/caches/$version',
          paths: [d],
          size: size,
          safety: SafetyLevel.safe,
          whenCleaned: 'Rebuilt locally the next time a project builds with this version.',
          reason: used
              ? 'A project uses Gradle $version. Cleaning makes its next build slower.'
              : 'No project uses Gradle $version.',
          lastUsed: FileInfo.modified(d),
        ),
      );
    }
    void group(
      String key,
      List<String> paths,
      String title,
      String subtitle,
      SafetyLevel safety,
      String explanation,
      String when,
    ) {
      if (paths.isEmpty) return;
      final s = Sizer.sizeOfAll(paths);
      if (s < 1000000) return;
      out.add(
        item(
          key,
          title: title,
          subtitle: subtitle,
          paths: paths,
          size: s,
          safety: safety,
          explanation: explanation,
          whenCleaned: when,
        ),
      );
    }

    group(
      'modules',
      ctx.glob('.gradle/caches/modules-2'),
      'Downloaded libraries',
      '~/.gradle/caches/modules-2',
      SafetyLevel.redownload,
      'Every library your projects downloaded.',
      'The next build downloads what it needs again.',
    );
    group(
      'outputs',
      [
        ...ctx.glob('.gradle/caches/build-cache-*'),
        ...ctx.glob('.gradle/caches/transforms-*'),
        ...ctx.glob('.gradle/caches/jars-*'),
      ],
      'Outputs of earlier builds',
      'Caches shared by every Gradle version',
      SafetyLevel.safe,
      'Caches shared by every Gradle version: build outputs and transformed libraries.',
      'Rebuilt locally. No internet required.',
    );
    group(
      'daemon-logs',
      ctx.glob('.gradle/daemon/*/*.log'),
      'Gradle daemon logs',
      '~/.gradle/daemon',
      SafetyLevel.safe,
      'Log files from old Gradle daemons.',
      'New daemons write new logs.',
    );
    return out;
  }
}

class FlutterRecipe extends Recipe {
  const FlutterRecipe();
  @override
  String get id => 'flutter';
  @override
  String get title => 'Flutter';
  @override
  RecipeGroup get group => RecipeGroup.flutter;
  @override
  String get summary =>
      'Flutter SDK versions, Dart analyzer data and packages.';

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final items = <CleanItem>[];
    final fvmDirs = ctx.os == Os.windows
        ? ctx.glob('AppData/Local/fvm/versions/*')
        : [...ctx.glob('fvm/versions/*'), ...ctx.glob('.fvm/versions/*')];
    for (final d in fvmDirs) {
      final v = baseName(d);
      final size = Sizer.size(d);
      if (size <= 0) continue;
      final pinned = ctx.usage.fvmPinned.contains(v);
      final isDefault = ctx.usage.fvmDefault == v;
      final channel = const [
        'stable',
        'beta',
        'master',
        'main',
        'dev',
      ].contains(v);
      final reason = isDefault
          ? 'Your global fvm default.'
          : pinned
          ? 'A project pins Flutter $v. Keep it.'
          : channel
          ? 'A channel checkout, used by `fvm use $v`.'
          : 'No project pins Flutter $v. fvm downloads it again if one does.';
      items.add(
        item(
          'fvm-$v',
          title: 'Flutter $v',
          subtitle: 'fvm version',
          paths: [d],
          size: size,
          safety: SafetyLevel.redownload,
          explanation: 'fvm installs one full Flutter SDK (2–3 GB) per version. Spaceboard reads every .fvmrc to see which versions your projects pin.',
          whenCleaned: 'fvm downloads it again if a project pins it.',
          reason: reason,
          lastUsed: FileInfo.modified(d),
          inUse: pinned || isDefault,
        ),
      );
    }
    final pubRoot = ctx.os == Os.windows
        ? 'AppData/Local/Pub/Cache'
        : '.pub-cache';
    final pub = [...ctx.glob('$pubRoot/hosted'), ...ctx.glob('$pubRoot/git')];
    if (pub.isNotEmpty) {
      final s = Sizer.sizeOfAll(pub);
      if (s >= 1000000) {
        items.add(
          item(
            'pub',
            title: 'Dart and Flutter packages',
            subtitle: ctx.tilde(ctx.path(pubRoot)),
            paths: pub,
            size: s,
            safety: SafetyLevel.redownload,
            explanation: 'Every Dart and Flutter package your projects downloaded. Global tools you activated are kept.',
            whenCleaned: '`flutter pub get` downloads the packages each project needs again.',
          ),
        );
      }
    }
    final dart = ctx.glob(
      ctx.os == Os.windows ? 'AppData/Local/.dartServer' : '.dartServer',
    );
    if (dart.isNotEmpty) {
      final s = Sizer.sizeOfAll(dart);
      if (s >= 1000000) {
        items.add(
          item(
            'dart-server',
            title: 'Dart Analyzer Cache',
            subtitle: ctx.tilde(dart.first),
            paths: dart,
            size: s,
            safety: SafetyLevel.safe,
            explanation: 'The Dart analysis server caches what it learns about your code here. It rebuilds it when you open a project.',
            whenCleaned:
                'Rebuilt locally the next time your editor analyzes a project.',
          ),
        );
      }
    }
    return items;
  }
}
