import '../fs.dart';
import '../models.dart';
import '../recipe.dart';
import '../usage.dart';

const packageCachesRecipe = PathRecipe(
  id: 'package-caches',
  title: 'Package manager caches',
  group: RecipeGroup.packages,
  summary: 'Download caches kept by package managers and build tools. Each tool fetches what it needs again.',
  safety: SafetyLevel.redownload,
  whenCleaned: 'Installs work the same; packages are downloaded again on the next install.',
  specs: [
    PathSpec(
      'pip cache',
      mac: ['Library/Caches/pip'],
      windows: ['AppData/Local/pip/Cache'],
      linux: ['.cache/pip'],
      subtitle: 'Downloaded Python wheels. pip downloads them again on the next install.',
    ),
    PathSpec(
      'Homebrew downloads',
      mac: ['Library/Caches/Homebrew'],
      linux: ['.cache/Homebrew'],
      subtitle: 'Installers for formulae that are already installed. Installed tools keep working.',
    ),
    PathSpec(
      'CocoaPods download cache',
      mac: ['Library/Caches/CocoaPods'],
      subtitle: 'Downloaded pod sources. `pod install` fetches them again.',
    ),
    PathSpec(
      'Swift package checkouts',
      mac: ['Library/Caches/org.swift.swiftpm'],
      subtitle: 'Xcode fetches them again on the next package resolve.',
    ),
    PathSpec(
      'Playwright browsers',
      mac: ['Library/Caches/ms-playwright'],
      windows: ['AppData/Local/ms-playwright'],
      linux: ['.cache/ms-playwright'],
      subtitle: 'Test browsers. `npx playwright install` downloads them again.',
    ),
    PathSpec(
      'Playwright browsers (Go)',
      mac: ['Library/Caches/ms-playwright-go'],
      windows: ['AppData/Local/ms-playwright-go'],
      linux: ['.cache/ms-playwright-go'],
      subtitle:
          'Test browsers for playwright-go. Downloaded again on next use.',
    ),
    PathSpec.everywhere('Cargo registry cache', [
      '.cargo/registry/cache',
    ], subtitle: 'Downloaded crate archives. Cargo downloads them again.'),
    PathSpec.everywhere('Go modules', [
      'go/pkg/mod',
    ], subtitle: 'Downloaded Go modules. `go build` downloads them again.'),
    PathSpec.everywhere('Maven repository', [
      '.m2/repository',
    ], subtitle: 'Downloaded Java libraries. Maven downloads them again.'),
    PathSpec(
      'Rust toolchain installer cache',
      mac: ['Library/Caches/puccinialin'],
      subtitle: 'Rust toolchain a Python build downloaded.',
    ),
  ],
);

const nodeCachesRecipe = PathRecipe(
  id: 'node-caches',
  title: 'Node package caches',
  group: RecipeGroup.node,
  summary: 'npm, Yarn, pnpm and Bun keep a copy of every package they ever downloaded.',
  safety: SafetyLevel.redownload,
  whenCleaned: 'Installs work the same; packages are downloaded again on the next install.',
  specs: [
    PathSpec(
      'npm cache',
      mac: ['.npm/_cacache'],
      windows: ['AppData/Local/npm-cache/_cacache'],
      linux: ['.npm/_cacache'],
    ),
    PathSpec(
      'Yarn cache',
      mac: ['Library/Caches/Yarn'],
      windows: ['AppData/Local/Yarn/Cache'],
      linux: ['.cache/yarn'],
    ),
    PathSpec(
      'pnpm store',
      mac: ['Library/pnpm/store'],
      windows: ['AppData/Local/pnpm/store'],
      linux: ['.local/share/pnpm/store'],
    ),
    PathSpec.everywhere('Bun cache', ['.bun/install/cache']),
    PathSpec(
      'node-gyp headers',
      mac: ['Library/Caches/node-gyp'],
      windows: ['AppData/Local/node-gyp/Cache'],
      linux: ['.cache/node-gyp'],
      subtitle: 'Node headers for native modules. Downloaded again when a module compiles.',
    ),
    PathSpec(
      'TypeScript type cache',
      mac: ['Library/Caches/typescript'],
      windows: ['AppData/Local/Microsoft/TypeScript'],
      linux: ['.cache/typescript'],
      subtitle: 'Type definitions the editor fetched automatically.',
    ),
  ],
);

class NodeVersionsRecipe extends Recipe {
  const NodeVersionsRecipe();
  @override
  String get id => 'nvm-versions';
  @override
  String get title => 'Node versions';
  @override
  RecipeGroup get group => RecipeGroup.node;
  @override
  String get summary =>
      'nvm keeps each Node.js version you installed. Spaceboard reads every .nvmrc and your nvm default.';

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final pattern = ctx.pick(
      mac: '.nvm/versions/node/v*',
      linux: '.nvm/versions/node/v*',
      windows: 'AppData/Roaming/nvm/v*',
    )!;
    final versions = ctx.glob(pattern);
    final out = <CleanItem>[];
    for (final d in versions) {
      final v = baseName(d);
      final major = UsageParsers.nodeMajor(v);
      if (major == null) continue;
      final size = Sizer.size(d);
      if (size <= 0) continue;
      final isDefault = ctx.usage.nvmDefaultMajor == major;
      final used = ctx.usage.nodeMajors.contains(major);
      final only = versions.length == 1;
      final reason = only
          ? 'Your only Node version.'
          : isDefault
          ? 'Your nvm default.'
          : used
          ? 'A project asks for Node $major.'
          : 'Nothing asks for Node $major. nvm downloads it again with `nvm install $major`.';
      out.add(
        item(
          v,
          title: 'Node $v',
          subtitle: 'nvm',
          paths: [d],
          size: size,
          safety: SafetyLevel.redownload,
          whenCleaned:
              'Global npm packages installed for this version go with it.',
          reason: reason,
          lastUsed: FileInfo.modified(d),
          inUse: only || isDefault || used,
        ),
      );
    }
    return out;
  }
}

class CocoaPodsReposRecipe extends Recipe {
  const CocoaPodsReposRecipe();
  @override
  String get id => 'cocoapods-repos';
  @override
  String get title => 'CocoaPods spec repos';
  @override
  RecipeGroup get group => RecipeGroup.packages;
  @override
  Set<Os> get platforms => const {Os.macos};
  @override
  String get summary =>
      "CocoaPods used to clone the whole public specs repo (5+ GB) with git. Modern CocoaPods uses the small 'trunk' CDN instead, unless a Podfile still names the git repo as a source.";

  @override
  Future<List<CleanItem>> scan(ScanContext ctx) async {
    final out = <CleanItem>[];
    for (final d in ctx.glob('.cocoapods/repos/*')) {
      final name = baseName(d);
      final size = Sizer.size(d);
      if (size < 1000000) continue;
      final gitUsers = ctx.usage.cocoaPodsGitUsers;
      if (name == 'master' || name == 'cocoapods') {
        final used = gitUsers.isNotEmpty;
        out.add(
          item(
            name,
            title: 'Public specs repo (git)',
            subtitle: '~/.cocoapods/repos/$name',
            paths: [d],
            size: size,
            safety: SafetyLevel.redownload,
            whenCleaned:
                'Cloned again only if a Podfile names the git specs source.',
            reason: used
                ? '${gitUsers.length} Podfile(s) still use the git specs source.'
                : 'No Podfile on this Mac uses the git specs source; CocoaPods uses the CDN instead.',
            inUse: used,
          ),
        );
      } else if (name == 'trunk') {
        out.add(
          item(
            name,
            title: 'Trunk CDN index',
            subtitle: '~/.cocoapods/repos/trunk',
            paths: [d],
            size: size,
            safety: SafetyLevel.safe,
            whenCleaned: 'Index of the CDN source. CocoaPods rebuilds it on the next `pod install`.',
          ),
        );
      } else {
        out.add(
          item(
            name,
            title: name,
            subtitle: '~/.cocoapods/repos/$name',
            paths: [d],
            size: size,
            safety: SafetyLevel.review,
            whenCleaned: 'Projects using this spec repo need it added again.',
            reason: 'A private or custom spec repo.',
          ),
        );
      }
    }
    return out;
  }
}

const dockerRecipe = PathRecipe(
  id: 'docker',
  title: 'Docker virtual disk',
  group: RecipeGroup.packages,
  summary: 'Docker Desktop keeps every image, container and volume inside one virtual disk. Removing files from it by hand would corrupt it, so clean it from Docker itself.',
  safety: SafetyLevel.manual,
  whenCleaned: 'Holds your images and volumes. Clean unused ones from Docker.',
  specs: [
    PathSpec(
      'Docker virtual disk',
      mac: ['Library/Containers/com.docker.docker/Data/vms'],
      windows: ['AppData/Local/Docker/wsl'],
      linux: ['.docker/desktop/vms'],
      subtitle: 'Images, containers, volumes and build cache',
    ),
  ],
  method: ManualCleanup(
    'Run `docker system prune -a` in a terminal, or open Docker Desktop › Settings › Resources and reduce the disk.',
  ),
);
