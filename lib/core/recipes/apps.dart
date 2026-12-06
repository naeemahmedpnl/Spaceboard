import '../fs.dart';
import '../models.dart';
import '../recipe.dart';

/// A Chromium browser and where it keeps its profiles and caches on each OS (relative to home).
class Browser {
  const Browser(
    this.name, {
    this.mac,
    this.macCaches,
    this.windows,
    this.linux,
    this.linuxCaches,
    this.appId = '',
  });
  final String name;
  final String? mac, macCaches, windows, linux, linuxCaches;
  final String appId;

  String? supportFor(Os os) => switch (os) {
    Os.macos => mac,
    Os.windows => windows,
    Os.linux => linux,
  };
  String? cachesFor(Os os) => switch (os) {
    Os.macos => macCaches,
    Os.windows => null,
    Os.linux => linuxCaches,
  };
}

const chromiumBrowsers = [
  Browser(
    'Chrome',
    mac: 'Library/Application Support/Google/Chrome',
    macCaches: 'Library/Caches/Google/Chrome',
    windows: 'AppData/Local/Google/Chrome/User Data',
    linux: '.config/google-chrome',
    linuxCaches: '.cache/google-chrome',
    appId: 'com.google.Chrome',
  ),
  Browser(
    'Brave',
    mac: 'Library/Application Support/BraveSoftware/Brave-Browser',
    macCaches: 'Library/Caches/BraveSoftware/Brave-Browser',
    windows: 'AppData/Local/BraveSoftware/Brave-Browser/User Data',
    linux: '.config/BraveSoftware/Brave-Browser',
    linuxCaches: '.cache/BraveSoftware/Brave-Browser',
    appId: 'com.brave.Browser',
  ),
  Browser(
    'Edge',
    mac: 'Library/Application Support/Microsoft Edge',
    macCaches: 'Library/Caches/Microsoft Edge',
    windows: 'AppData/Local/Microsoft/Edge/User Data',
    linux: '.config/microsoft-edge',
    linuxCaches: '.cache/microsoft-edge',
    appId: 'com.microsoft.edgemac',
  ),
  Browser(
    'Arc',
    mac: 'Library/Application Support/Arc/User Data',
    macCaches: 'Library/Caches/Arc',
    appId: 'company.thebrowser.Browser',
  ),
  Browser(
    'Vivaldi',
    mac: 'Library/Application Support/Vivaldi',
    macCaches: 'Library/Caches/Vivaldi',
    windows: 'AppData/Local/Vivaldi/User Data',
    linux: '.config/vivaldi',
    linuxCaches: '.cache/vivaldi',
    appId: 'com.vivaldi.Vivaldi',
  ),
  Browser(
    'Chromium',
    mac: 'Library/Application Support/Chromium',
    macCaches: 'Library/Caches/Chromium',
    windows: 'AppData/Local/Chromium/User Data',
    linux: '.config/chromium',
    linuxCaches: '.cache/chromium',
    appId: 'org.chromium.Chromium',
  ),
];

class BrowserCachesRecipe extends Recipe {
  const BrowserCachesRecipe();
  @override
  String get id => 'browser-caches';
  @override
  String get title => 'Browser caches';
  @override
  RecipeGroup get group => RecipeGroup.apps;
  @override
  String get summary =>
      'Browsers keep images, scripts and offline copies of sites so pages open faster. Passwords, history, bookmarks and logins are stored elsewhere and are not touched.';

  static const shaderDirs = [
    'Code Cache',
    'GPUCache',
    'DawnGraphiteCache',
    'DawnWebGPUCache',
    'GrShaderCache',
    'ShaderCache',
  ];

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final items = <CleanItem>[];
    for (final b in chromiumBrowsers) {
      final support = b.supportFor(ctx.os);
      if (support == null) continue;
      final caches = b.cachesFor(ctx.os);
      final cache = [
        if (caches != null) ...ctx.glob(caches),
        ...ctx.glob('$support/*/Cache'),
        for (final d in shaderDirs) ...[
          ...ctx.glob('$support/*/$d'),
          ...ctx.glob('$support/$d'),
        ],
      ];
      _add(
        items,
        ctx,
        '${b.name}-cache',
        '${b.name}: website files, scripts and shaders',
        cache,
        SafetyLevel.safe,
        when: 'Sites re-download what they need. You stay logged in; history and passwords are kept.',
        apps: [b.appId],
      );
      _add(
        items,
        ctx,
        '${b.name}-offline',
        '${b.name}: offline site data',
        ctx.glob('$support/*/Service Worker/CacheStorage'),
        SafetyLevel.redownload,
        explanation: 'Files sites saved to work offline.',
        when: 'Sites that work offline download these files again. You stay logged in.',
        apps: [b.appId],
      );
      _add(
        items,
        ctx,
        '${b.name}-ai',
        '${b.name}: built-in AI model',
        ctx.glob('$support/OptGuideOnDeviceModel'),
        SafetyLevel.redownload,
        explanation: 'Built-in AI model used by browser features.',
        when:
            '${b.name} downloads it again if its on-device AI features are turned on.',
        apps: [b.appId],
      );
    }
    final firefox = ctx.pick(
      mac: 'Library/Caches/Firefox/Profiles/*',
      windows: 'AppData/Local/Mozilla/Firefox/Profiles/*/cache2',
      linux: '.cache/mozilla/firefox/*/cache2',
    );
    if (firefox != null) {
      _add(
        items,
        ctx,
        'firefox-cache',
        'Firefox: website files',
        ctx.glob(firefox),
        SafetyLevel.safe,
        when:
            'Sites re-download what they need. History and passwords are kept.',
        apps: ['org.mozilla.firefox'],
      );
    }
    if (ctx.os == Os.macos) {
      _add(
        items,
        ctx,
        'safari-cache',
        'Safari: website files',
        ctx.glob('Library/Caches/com.apple.Safari'),
        SafetyLevel.safe,
        when: 'Safari re-downloads what sites need. History and passwords are kept.',
        apps: ['com.apple.Safari'],
      );
    }
    return items;
  }

  void _add(
    List<CleanItem> items,
    ScanContext ctx,
    String key,
    String title,
    List<String> paths,
    SafetyLevel safety, {
    String? explanation,
    required String when,
    required List<String> apps,
  }) {
    final unique = paths.toSet().toList();
    if (unique.isEmpty) return;
    final size = Sizer.sizeOfAll(unique);
    if (size < 5000000) return;
    items.add(
      item(
        key,
        title: title,
        subtitle: unique.length == 1
            ? ctx.tilde(unique.first)
            : '${unique.length} folders',
        paths: unique,
        size: size,
        safety: safety,
        explanation: explanation,
        whenCleaned: when,
        apps: apps,
      ),
    );
  }
}

class EditorCachesRecipe extends Recipe {
  const EditorCachesRecipe();
  @override
  String get id => 'editor-caches';
  @override
  String get title => 'Code editor caches';
  @override
  RecipeGroup get group => RecipeGroup.apps;
  @override
  String get summary =>
      'VS Code-based editors keep compiled code, GPU shaders, extension downloads and logs. Settings, extensions and history are kept.';

  static const editors = [
    ('VS Code', 'Code', 'com.microsoft.VSCode'),
    ('Cursor', 'Cursor', 'com.todesktop.230313mzl4w4u92'),
    ('Windsurf', 'Windsurf', 'com.exafunction.windsurf'),
    ('Antigravity', 'Antigravity', 'com.google.antigravity'),
    ('Antigravity IDE', 'Antigravity IDE', 'com.google.antigravity'),
  ];
  static const parts = [
    'Cache',
    'CachedData',
    'GPUCache',
    'Code Cache',
    'CachedExtensionVSIXs',
    'CachedProfilesData',
    'logs',
    'DawnGraphiteCache',
    'DawnWebGPUCache',
    'Service Worker/CacheStorage',
  ];

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final root = ctx.pick(
      mac: 'Library/Application Support',
      windows: 'AppData/Roaming',
      linux: '.config',
    )!;
    final out = <CleanItem>[];
    for (final (name, folder, appId) in editors) {
      final paths = [for (final p in parts) ...ctx.glob('$root/$folder/$p')];
      final size = Sizer.sizeOfAll(paths);
      if (size < 5000000) continue;
      out.add(
        item(
          folder,
          title: name,
          subtitle: 'Compiled code, shaders, extension downloads, logs',
          paths: paths,
          size: size,
          safety: SafetyLevel.safe,
          whenCleaned:
              '$name rebuilds these on launch. Settings, extensions and chats are kept.',
          apps: [appId],
        ),
      );
    }
    return out;
  }
}

/// Apps that update themselves leave the downloaded update behind (macOS).
class AppUpdatesRecipe extends Recipe {
  const AppUpdatesRecipe();
  @override
  String get id => 'app-updates';
  @override
  String get title => 'Old app updates';
  @override
  RecipeGroup get group => RecipeGroup.apps;
  @override
  Set<Os> get platforms => const {Os.macos};
  @override
  String get summary =>
      'Apps that update themselves (Sparkle, Squirrel/ShipIt) leave the downloaded update behind after installing it.';

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final out = <CleanItem>[];
    for (final p in [
      ...ctx.glob('Library/Caches/*/org.sparkle-project.Sparkle'),
      ...ctx.glob('Library/Caches/*.ShipIt'),
    ]) {
      final size = Sizer.size(p);
      if (size < 5000000) continue;
      final owner = p.endsWith('.ShipIt')
          ? baseName(p).replaceAll('.ShipIt', '')
          : baseName(dirName(p));
      out.add(
        item(
          p,
          title: owner,
          subtitle: ctx.tilde(p),
          paths: [p],
          size: size,
          safety: SafetyLevel.safe,
          whenCleaned: 'An update that was already installed. The app downloads the next one itself.',
        ),
      );
    }
    return out;
  }
}

const chatMediaRecipe = PathRecipe(
  id: 'chat-media',
  title: 'Chat media',
  group: RecipeGroup.apps,
  summary: "Photos, videos and files received in chats. Deleting them from Finder would break the app's database, so clean them from the app's own storage screen.",
  safety: SafetyLevel.manual,
  whenCleaned: 'Your chat media. Only you can decide which chats to clear.',
  only: {Os.macos},
  specs: [
    PathSpec(
      'WhatsApp media',
      mac: [
        'Library/Group Containers/group.net.whatsapp.WhatsApp.shared/Message/Media',
      ],
      subtitle: 'Photos, videos and documents from chats',
    ),
    PathSpec(
      'Telegram media',
      mac: [
        'Library/Group Containers/6N38VWS5BX.ru.keepcoder.Telegram',
        'Library/Group Containers/6N38VWS5BX.org.telegram.desktop',
      ],
      subtitle: 'Photos, videos and documents from chats',
    ),
  ],
  method: ManualCleanup(
    'WhatsApp: Settings › Storage and Data › Manage Storage. Start with large files and forwarded media.\nTelegram: Settings › Data and Storage › Storage Usage › Clear.',
  ),
);
