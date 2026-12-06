// ignore_for_file: avoid_print
// Runs a scan from the command line, for checking recipes without the app:
//   dart run tool/scan_cli.dart
// It only reads; nothing is changed.
import 'package:spaceboard/core/fs.dart';
import 'package:spaceboard/core/models.dart';
import 'package:spaceboard/core/scan_engine.dart';

Future<void> main() async {
  final r = await ScanEngine.run(
    home: homeDirectory(),
    progress: (p) => print('… $p'),
  );
  final byGroup = <RecipeGroup, List<CleanItem>>{};
  for (final i in r.items) {
    byGroup.putIfAbsent(i.group, () => []).add(i);
  }
  for (final g in RecipeGroup.values) {
    final items = byGroup[g] ?? const [];
    if (items.isEmpty) continue;
    final total = items.fold<int>(0, (s, i) => s + i.sizeBytes);
    print('\n${g.title}: ${formatBytes(total)} in ${items.length} items');
    for (final i in items..sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes))) {
      print(
        '  ${formatBytes(i.sizeBytes).padLeft(9)}  ${i.safety.title.padRight(11)} ${i.inUse ? '[in use] ' : ''}${i.title}',
      );
    }
  }
  print(
    '\n${r.items.length} items, ${r.usage.projectCount} projects, ${r.duration.inMilliseconds} ms',
  );
}
