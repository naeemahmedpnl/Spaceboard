/// Reads Chrome, Brave, Edge, Arc, Vivaldi and Firefox profiles. View only.
library;

import 'dart:convert';
import 'dart:isolate';

import 'fs.dart';
import 'recipes/apps.dart';

enum ProfilePartKind {
  cache(
    'Cache: website files',
    'Images, scripts and shaders. Rebuilt as you browse.',
  ),
  siteData(
    'Site storage & logins',
    'Logins, saved site state and databases. Cleaning would sign you out.',
  ),
  extensions(
    'Extensions',
    'Installed extensions, their settings and web apps.',
  ),
  history('History', 'Browsing history, tabs and favicons.'),
  other(
    'Settings and everything else',
    'Settings, bookmarks, passwords and everything else.',
  );

  const ProfilePartKind(this.title, this.detail);
  final String title, detail;
}

class ProfilePart {
  const ProfilePart(this.kind, this.size);
  final ProfilePartKind kind;
  final int size;
}

class BrowserProfile {
  const BrowserProfile({
    required this.browser,
    required this.name,
    this.email,
    required this.folder,
    required this.path,
    required this.size,
    required this.parts,
  });
  final String browser, name, folder, path;
  final String? email;
  final int size;
  final List<ProfilePart> parts;
}

class BrowserProfiles {
  static const partFolders = {
    ProfilePartKind.cache: [
      'Cache',
      'Code Cache',
      'GPUCache',
      'DawnGraphiteCache',
      'DawnWebGPUCache',
      'Service Worker/CacheStorage',
      'Shared Dictionary',
    ],
    ProfilePartKind.siteData: [
      'Local Storage',
      'Session Storage',
      'IndexedDB',
      'Service Worker/Database',
      'File System',
      'Cookies',
      'databases',
    ],
    ProfilePartKind.extensions: [
      'Extensions',
      'Local Extension Settings',
      'Sync Extension Settings',
      'Extension State',
      'Web Applications',
    ],
    ProfilePartKind.history: [
      'History',
      'Favicons',
      'Top Sites',
      'Visited Links',
      'Sessions',
    ],
  };

  static Future<List<BrowserProfile>> scan(String home) {
    final os = currentOs;
    return Isolate.run(() => _scan(home, os));
  }

  static List<BrowserProfile> _scan(String home, Os os) {
    final out = <BrowserProfile>[];
    for (final b in chromiumBrowsers) {
      final rel = b.supportFor(os);
      if (rel == null) continue;
      final base = joinPath(home, rel);
      if (!FileInfo.isDirectory(base)) continue;
      Map info = const {};
      try {
        final j = jsonDecode(
          FileInfo.readText(joinPath(base, 'Local State'), limit: 8000000) ??
              '{}',
        );
        info =
            ((j as Map)['profile'] as Map?)?['info_cache'] as Map? ?? const {};
      } catch (_) {}
      final folders = info.isEmpty
          ? FileInfo.children(base)
                .map(baseName)
                .where((n) => n == 'Default' || n.startsWith('Profile '))
                .toList()
          : info.keys.cast<String>().toList();
      for (final folder in folders) {
        final dir = joinPath(base, folder);
        if (!FileInfo.isDirectory(dir)) continue;
        final total = Sizer.size(dir);
        final cachesRel = b.cachesFor(os);
        final external = cachesRel == null
            ? 0
            : Sizer.size(joinPath(home, '$cachesRel/$folder'));
        final parts = <ProfilePart>[];
        var counted = 0;
        for (final kind in [
          ProfilePartKind.cache,
          ProfilePartKind.siteData,
          ProfilePartKind.extensions,
          ProfilePartKind.history,
        ]) {
          var s = Sizer.sizeOfAll([
            for (final f in partFolders[kind]!) joinPath(dir, f),
          ]);
          counted += s;
          if (kind == ProfilePartKind.cache) s += external;
          parts.add(ProfilePart(kind, s));
        }
        parts.add(
          ProfilePart(
            ProfilePartKind.other,
            (total - counted).clamp(0, 1 << 62),
          ),
        );
        final meta = info[folder] as Map?;
        final email = meta?['user_name'] as String?;
        out.add(
          BrowserProfile(
            browser: b.name,
            name: meta?['name'] as String? ?? folder,
            email: (email == null || email.isEmpty) ? null : email,
            folder: folder,
            path: dir,
            size: total + external,
            parts: parts,
          ),
        );
      }
    }
    // Firefox
    final ffRel = switch (os) {
      Os.macos => 'Library/Application Support/Firefox',
      Os.windows => 'AppData/Roaming/Mozilla/Firefox',
      Os.linux => '.mozilla/firefox',
    };
    final ff = joinPath(home, ffRel);
    final ini = FileInfo.readText(joinPath(ff, 'profiles.ini'));
    if (ini != null) {
      String? name;
      for (final raw in ini.split('\n')) {
        final line = raw.trim();
        if (line.startsWith('Name=')) name = line.substring(5);
        if (!line.startsWith('Path=')) continue;
        final rel = line.substring(5);
        final dir = rel.startsWith('/') || rel.contains(':')
            ? rel
            : joinPath(ff, rel);
        if (!FileInfo.isDirectory(dir)) continue;
        final cacheDir = switch (os) {
          Os.macos => joinPath(
            home,
            'Library/Caches/Firefox/Profiles/${baseName(dir)}',
          ),
          Os.windows => joinPath(
            home,
            'AppData/Local/Mozilla/Firefox/Profiles/${baseName(dir)}',
          ),
          Os.linux => joinPath(home, '.cache/mozilla/firefox/${baseName(dir)}'),
        };
        final total = Sizer.size(dir), c = Sizer.size(cacheDir);
        final site = Sizer.size(joinPath(dir, 'storage'));
        final ext = Sizer.size(joinPath(dir, 'extensions'));
        final hist = Sizer.sizeOfAll([
          joinPath(dir, 'places.sqlite'),
          joinPath(dir, 'favicons.sqlite'),
        ]);
        out.add(
          BrowserProfile(
            browser: 'Firefox',
            name: name ?? baseName(dir),
            folder: baseName(dir),
            path: dir,
            size: total + c,
            parts: [
              ProfilePart(ProfilePartKind.cache, c),
              ProfilePart(ProfilePartKind.siteData, site),
              ProfilePart(ProfilePartKind.extensions, ext),
              ProfilePart(ProfilePartKind.history, hist),
              ProfilePart(
                ProfilePartKind.other,
                (total - site - ext - hist).clamp(0, 1 << 62),
              ),
            ],
          ),
        );
      }
    }
    return out..sort((a, b) => b.size.compareTo(a.size));
  }
}
