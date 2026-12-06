import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:spaceboard/core/cleaner.dart';
import 'package:spaceboard/core/duplicates.dart';
import 'package:spaceboard/core/fs.dart';
import 'package:spaceboard/core/models.dart';
import 'package:spaceboard/core/recipe.dart';
import 'package:spaceboard/core/recipes/gradle_flutter.dart';
import 'package:spaceboard/core/scan_engine.dart';
import 'package:spaceboard/core/space_map.dart';
import 'package:spaceboard/core/stores.dart';
import 'package:spaceboard/core/usage.dart';

/// Writes [bytes] bytes to home/rel, creating folders on the way.
void put(String home, String rel, {int bytes = 10, String? text}) {
  final f = File(joinPath(home, rel));
  f.parent.createSync(recursive: true);
  text != null
      ? f.writeAsStringSync(text)
      : f.writeAsBytesSync(List.filled(bytes, 7));
}

void main() {
  late Directory tmp;
  late String home;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spaceboard_test');
    home = tmp.resolveSymbolicLinksSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('formatBytes', () {
    test('decimal units like Finder', () {
      expect(formatBytes(0), 'Zero KB');
      expect(formatBytes(512), '512 bytes');
      expect(formatBytes(1000), '1 KB');
      expect(formatBytes(1500000), '1.5 MB');
      expect(formatBytes(12340000000), '12.3 GB');
      expect(formatBytes(250000000000), '250 GB');
    });
  });

  group('parsers', () {
    test('gradle versions', () {
      expect(
        UsageParsers.gradleVersionFromWrapper(
          r'distributionUrl=https\://services.gradle.org/distributions/gradle-8.7-bin.zip',
        ),
        '8.7',
      );
      expect(
        UsageParsers.gradleVersionFromWrapper('x/gradle-7.6.1-all.zip'),
        '7.6.1',
      );
      expect(UsageParsers.gradleVersionFromDistFolder('gradle-8.7-bin'), '8.7');
      expect(UsageParsers.gradleVersionFromDistFolder('caches'), isNull);
    });
    test('node majors', () {
      expect(UsageParsers.nodeMajor('v18.17.0'), 18);
      expect(UsageParsers.nodeMajor(' 20\n'), 20);
      expect(UsageParsers.nodeMajor('lts/hydrogen'), isNull);
    });
    test('podfile git specs', () {
      expect(
        UsageParsers.usesGitSpecs(
          "source 'https://github.com/CocoaPods/Specs.git'",
        ),
        isTrue,
      );
      expect(
        UsageParsers.usesGitSpecs(
          "# source 'https://github.com/CocoaPods/Specs.git'",
        ),
        isFalse,
      );
      expect(
        UsageParsers.usesGitSpecs("source 'https://cdn.cocoapods.org/'"),
        isFalse,
      );
    });
    test('version compare', () {
      expect(UsageParsers.versionLess('9.9', '10.2'), isTrue);
      expect(UsageParsers.versionLess('25.0.3', '25.0.10'), isTrue);
      expect(UsageParsers.compareVersions('8.7', '8.7'), 0);
    });
    test('project scan reads gradle, node and fvm settings', () {
      put(
        home,
        'code/app/gradle/wrapper/gradle-wrapper.properties',
        text: 'distributionUrl=https\\://x/gradle-8.4-bin.zip',
      );
      put(home, 'code/app/build.gradle', text: '');
      put(home, 'code/web/.nvmrc', text: 'v20.1.0');
      put(home, 'code/web/package.json', text: '{}');
      put(home, 'code/flut/.fvmrc', text: '{"flutter":"3.22.0"}');
      put(home, 'code/flut/pubspec.yaml', text: 'name: x');
      final u = UsageParsers.scan([joinPath(home, 'code')], home);
      expect(u.gradleVersions, contains('8.4'));
      expect(u.nodeMajors, contains(20));
      expect(u.projectCount, greaterThanOrEqualTo(2));
    });
  });

  group('glob', () {
    test('wildcards skip hidden names', () {
      put(home, 'a/one.txt');
      put(home, 'a/two.txt');
      put(home, 'a/.hidden.txt');
      put(home, 'a/v1/x');
      put(home, 'a/v2/x');
      expect(Glob.expand('a/*.txt', home).map(baseName), [
        'one.txt',
        'two.txt',
      ]);
      expect(Glob.expand('a/v[0-9]', home).map(baseName), ['v1', 'v2']);
      expect(Glob.expand('a/.h*', home).map(baseName), ['.hidden.txt']);
      expect(Glob.expand('missing/*', home), isEmpty);
    });
  });

  group('treemap', () {
    test('fills the rectangle without overlap', () {
      final rects = treemapLayout([
        50,
        25,
        15,
        10,
      ], const TreeRect(0, 0, 200, 100));
      final area = rects.fold<double>(0, (s, r) => s + r.w * r.h);
      expect(area, closeTo(20000, 0.01));
      expect(rects.first.w * rects.first.h, closeTo(10000, 0.01));
      for (final r in rects) {
        expect(r.x, greaterThanOrEqualTo(-0.001));
        expect(r.y, greaterThanOrEqualTo(-0.001));
        expect(r.x + r.w, lessThanOrEqualTo(200.001));
        expect(r.y + r.h, lessThanOrEqualTo(100.001));
      }
    });
    test('empty input', () {
      expect(treemapLayout([], const TreeRect(0, 0, 10, 10)), isEmpty);
    });
  });

  group('recipes on a fake home', () {
    test('unused Gradle versions are suggested, used ones are kept', () async {
      put(
        home,
        '.gradle/wrapper/dists/gradle-8.4-bin/abc/gradle-8.4-bin.zip.ok',
      );
      put(
        home,
        '.gradle/wrapper/dists/gradle-8.4-bin/abc/lib.jar',
        bytes: 20000,
      );
      put(
        home,
        '.gradle/wrapper/dists/gradle-7.0-bin/def/gradle-7.0-bin.zip.ok',
      );
      put(
        home,
        '.gradle/wrapper/dists/gradle-7.0-bin/def/lib.jar',
        bytes: 20000,
      );
      final usage = ProjectUsage()..gradleVersions.add('8.4');
      final items = await const GradleDistributionsRecipe().scan(
        ScanContext(home: home, usage: usage, os: currentOs),
      );
      final byTitle = {for (final i in items) i.title: i};
      expect(byTitle['Gradle 8.4']!.inUse, isTrue);
      expect(byTitle['Gradle 8.4']!.isCleanable, isFalse);
      expect(byTitle['Gradle 7.0']!.inUse, isFalse);
      expect(byTitle['Gradle 7.0']!.isCleanable, isTrue);
    });

    test('the full engine runs on an empty home without errors', () async {
      final result = await ScanEngine.run(home: home);
      expect(result.items.map((i) => i.id).toSet().length, result.items.length);
    });

    test('a progress callback holding unsendable objects does not break the isolates', () async {
      final port = ReceivePort(); // can't be sent to another isolate
      final phases = <String>[];
      await ScanEngine.run(
        home: home,
        progress: (p) {
          phases.add(p);
          port.hashCode;
        },
      );
      put(home, 'Documents/a.bin', bytes: 2000);
      await SpaceMapper.map(home, progress: (n) => port.hashCode);
      port.close();
      expect(phases, isNotEmpty);
    });

    test('every recipe has a unique id and runs on this OS', () {
      final ids = ScanEngine.allRecipes.map((r) => r.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ScanEngine.recipesFor(currentOs), isNotEmpty);
    });
  });

  group('space map', () {
    test('nests folders and adds up sizes', () async {
      put(home, 'Library/Caches/big.bin', bytes: 300000);
      put(home, 'Library/small.txt', bytes: 5000);
      put(home, 'Documents/a/b/c.bin', bytes: 200000);
      put(home, 'top.bin', bytes: 100000);
      final root = await SpaceMapper.map(home);
      final names = {for (final c in root.children) c.name: c};
      expect(names.keys, containsAll(['Library', 'Documents', 'top.bin']));
      final lib = names['Library']!;
      expect(lib.isFolder, isTrue);
      expect(lib.children.map((c) => c.name), contains('Caches'));
      expect(lib.size, lib.children.fold<int>(0, (s, c) => s + c.size));
      expect(root.size, root.children.fold<int>(0, (s, c) => s + c.size));
      expect(lib.children.first.trail.map((n) => n.name).toList(), [
        'Home',
        'Library',
        'Caches',
      ]);
    });
  });

  group('cleaner', () {
    test('trash and undo put files back', () async {
      put(home, 'junk/cache.bin', bytes: 100);
      final trash = joinPath(home, 'Trash');
      Directory(trash).createSync();
      final item = CleanItem(
        recipeId: 'test',
        recipeTitle: 'Test',
        group: RecipeGroup.system,
        key: 'junk',
        title: 'Junk',
        paths: [joinPath(home, 'junk')],
        sizeBytes: 100,
        safety: SafetyLevel.safe,
        explanation: '',
        whenCleaned: '',
      );
      final result = await Cleaner.clean([item], (p) async {
        final dest = joinPath(trash, baseName(p));
        await Directory(p).rename(dest);
        return dest;
      });
      expect(result.records, hasLength(1));
      expect(FileInfo.exists(joinPath(home, 'junk')), isFalse);
      final record = CleanupRecord.fromJson(result.records.first.toJson());
      expect(record.canUndo, isTrue);
      await Cleaner.undo(record);
      expect(FileInfo.exists(joinPath(home, 'junk/cache.bin')), isTrue);
      expect(record.canUndo, isFalse);
    });

    test('items in use are never cleaned', () async {
      put(home, 'keep/x');
      final item = CleanItem(
        recipeId: 't',
        recipeTitle: 'T',
        group: RecipeGroup.system,
        key: 'k',
        title: 'K',
        paths: [joinPath(home, 'keep')],
        sizeBytes: 1,
        safety: SafetyLevel.safe,
        explanation: '',
        whenCleaned: '',
        inUse: true,
      );
      final result = await Cleaner.clean([
        item,
      ], (p) async => throw StateError('should not trash'));
      expect(result.records, isEmpty);
      expect(FileInfo.exists(joinPath(home, 'keep/x')), isTrue);
    });
  });

  group('duplicates', () {
    test('finds identical files and keeps one', () async {
      final data = List.generate(70000, (i) => i % 251);
      for (final rel in ['Documents/a.bin', 'Downloads/deep/b.bin']) {
        final f = File(joinPath(home, rel))..parent.createSync(recursive: true);
        f.writeAsBytesSync(data);
      }
      put(home, 'Documents/other.bin', bytes: 70000);
      final sets = await DuplicateFinder.find(home, minSize: 1000);
      expect(sets, hasLength(1));
      expect(sets.first.files, hasLength(2));
      expect(sets.first.extraBytes, 70000);
      expect(
        baseName(KeepStrategy.leastNested.keeper(sets.first).path),
        'a.bin',
      );
    });
  });

  group('stores', () {
    test('json round trip and keep rules', () {
      final store = JsonStore('test', directory: home);
      store.save({
        'rules': [KeepRule('a:b', 'Thing').toJson()],
      });
      final back = (store.load() as Map)['rules'] as List;
      expect(KeepRule.fromJson((back.first as Map).cast()).itemId, 'a:b');
    });
  });
}
