import '../fs.dart';
import '../models.dart';
import '../recipe.dart';

const appLogsRecipe = PathRecipe(
  id: 'app-logs',
  title: 'App logs',
  group: RecipeGroup.system,
  summary: 'Log files apps write while running. They start fresh.',
  safety: SafetyLevel.safe,
  whenCleaned: 'Apps start new log files the next time they run.',
  only: {Os.macos},
  specs: [
    PathSpec(
      'App logs',
      mac: ['Library/Logs/*'],
      subtitle: '~/Library/Logs',
      exclude: {'CoreSimulator', 'DiagnosticReports'},
    ),
    PathSpec(
      'Simulator logs',
      mac: ['Library/Logs/CoreSimulator'],
      subtitle: 'Logs from iOS simulators.',
    ),
  ],
);

const mailDownloadsRecipe = PathRecipe(
  id: 'mail-downloads',
  title: 'Mail attachments opened',
  group: RecipeGroup.system,
  summary: 'Copies of attachments you opened. The originals stay in your mail.',
  safety: SafetyLevel.safe,
  whenCleaned: 'Mail makes a new copy the next time you open an attachment.',
  only: {Os.macos},
  specs: [
    PathSpec(
      'Mail attachments opened',
      mac: ['Library/Containers/com.apple.mail/Data/Library/Mail Downloads'],
      apps: ['com.apple.mail'],
    ),
  ],
);

const iosUpdatesRecipe = PathRecipe(
  id: 'ios-updates',
  title: 'iOS software updates',
  group: RecipeGroup.system,
  summary: 'Firmware downloaded for a device update. Apple serves it again if needed.',
  safety: SafetyLevel.redownload,
  whenCleaned: 'Apple serves it again when a device needs it.',
  specs: [
    PathSpec(
      'iPhone software updates',
      mac: ['Library/iTunes/iPhone Software Updates'],
      windows: [
        'AppData/Roaming/Apple Computer/iTunes/iPhone Software Updates',
      ],
    ),
    PathSpec(
      'iPad software updates',
      mac: ['Library/iTunes/iPad Software Updates'],
      windows: ['AppData/Roaming/Apple Computer/iTunes/iPad Software Updates'],
    ),
  ],
);

const xcodeDocsRecipe = PathRecipe(
  id: 'xcode-docs',
  title: 'Xcode documentation cache',
  group: RecipeGroup.system,
  summary: 'Offline developer docs. Xcode downloads them again when you open the docs.',
  safety: SafetyLevel.redownload,
  whenCleaned: 'Xcode downloads them again when you open the docs.',
  only: {Os.macos},
  specs: [
    PathSpec(
      'Xcode documentation cache',
      mac: ['Library/Developer/Xcode/DocumentationCache'],
      apps: ['com.apple.dt.Xcode'],
    ),
  ],
);

class TrashRecipe extends Recipe {
  const TrashRecipe();
  @override
  String get id => 'trash';
  @override
  String get title => 'Trash';
  @override
  RecipeGroup get group => RecipeGroup.system;
  @override
  Set<Os> get platforms => const {Os.macos, Os.linux};
  @override
  String get summary =>
      "Files in the Trash still take up space until you empty it. Emptying can't be undone, so Spaceboard leaves that to you.";

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final p = ctx.path(ctx.os == Os.macos ? '.Trash' : '.local/share/Trash');
    final size = Sizer.size(p);
    if (size <= 0) return const [];
    return [
      item(
        'trash',
        title: 'Trash',
        subtitle:
            'Everything you moved to the Trash, including Spaceboard cleanups',
        paths: [p],
        size: size,
        safety: SafetyLevel.manual,
        whenCleaned: 'Still takes space until emptied. Check nothing you need is in there first.',
        method: const ManualCleanup(
          "Open the Trash, check its contents, then choose Empty. This can't be undone.",
        ),
      ),
    ];
  }
}

class DeviceBackupsRecipe extends Recipe {
  const DeviceBackupsRecipe();
  @override
  String get id => 'iphone-backups';
  @override
  String get title => 'iPhone and iPad backups';
  @override
  RecipeGroup get group => RecipeGroup.system;
  @override
  Set<Os> get platforms => const {Os.macos, Os.windows};
  @override
  String get summary =>
      "Backups of your iPhone or iPad. Each one is a full copy of the device's data. Keep the latest backup of a device you still use, unless it backs up to iCloud.";

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final root = ctx.pick(
      mac: 'Library/Application Support/MobileSync/Backup/*',
      windows: 'AppData/Roaming/Apple Computer/MobileSync/Backup/*',
    )!;
    final backups = <(String, String, DateTime?)>[];
    for (final p in ctx.glob(root)) {
      final info = joinPath(p, 'Info.plist');
      final device =
          await Shell.plistValue(info, 'Device Name') ?? 'Unknown device';
      final dateText = await Shell.plistValue(info, 'Last Backup Date');
      backups.add((
        p,
        device,
        (dateText != null ? DateTime.tryParse(dateText) : null) ??
            FileInfo.modified(p),
      ));
    }
    final newest = <String, (String, DateTime?)>{};
    for (final b in backups) {
      final cur = newest[b.$2];
      if (cur == null || (b.$3 ?? DateTime(0)).isAfter(cur.$2 ?? DateTime(0))) {
        newest[b.$2] = (b.$1, b.$3);
      }
    }
    final out = <CleanItem>[];
    for (final (path, device, date) in backups) {
      final size = Sizer.size(path);
      if (size <= 0) continue;
      final isNewest = newest[device]?.$1 == path;
      out.add(
        item(
          baseName(path),
          title: '$device backup',
          subtitle:
              'Last backup ${date == null ? 'unknown date' : shortDate(date)}',
          paths: [path],
          size: size,
          safety: SafetyLevel.review,
          whenCleaned:
              'The backup is gone. Your device and iCloud are not affected.',
          reason: isNewest
              ? 'The most recent backup of this device. Keep it unless the device backs up to iCloud.'
              : 'An older backup. A newer backup of $device exists.',
          lastUsed: date,
        ),
      );
    }
    return out;
  }
}

String shortDate(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}
