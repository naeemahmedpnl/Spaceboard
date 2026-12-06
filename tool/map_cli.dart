// ignore_for_file: avoid_print
// Times the Space Map on this home folder and prints the biggest folders. Only reads.
//   dart run tool/map_cli.dart
import 'package:spaceboard/core/fs.dart';
import 'package:spaceboard/core/models.dart';
import 'package:spaceboard/core/space_map.dart';

Future<void> main() async {
  final sw = Stopwatch()..start();
  final root = await SpaceMapper.map(homeDirectory());
  print('Home: ${formatBytes(root.size)} in ${sw.elapsed.inSeconds} s');
  for (final c in root.children.take(12)) {
    print('  ${formatBytes(c.size).padLeft(9)}  ${c.name}');
  }
}
