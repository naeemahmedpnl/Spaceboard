/// Everything the screens show and every action they can take.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/browser_profiles.dart';
import '../core/cleaner.dart';
import '../core/duplicates.dart';
import '../core/fs.dart';
import '../core/models.dart';
import '../core/scan_engine.dart';
import '../core/space_map.dart';
import '../core/stores.dart';
import '../core/usage.dart';
import '../platform/native.dart';

enum Screen { dashboard, group, spaceMap, duplicates, profiles, history }

class AppState extends ChangeNotifier {
  AppState(this.native) {
    history = [
      for (final j
          in (_historyStore.load() as List? ?? const []).whereType<Map>())
        ?_tryRecord(j),
    ];
    keepRules = [
      for (final j in (_keepStore.load() as List? ?? const []).whereType<Map>())
        KeepRule.fromJson(j.cast()),
    ];
    extraFolders = [
      ...(_foldersStore.load() as List? ?? const []).whereType<String>(),
    ];
    final s = _settingsStore.load() as Map? ?? const {};
    onboarded = s['onboarded'] as bool? ?? false;
    showMenuBar = s['showMenuBarExtra'] as bool? ?? true;
    menuBarShowsFree = s['menuBarShowsFreeSpace'] as bool? ?? true;
    hasFullDiskAccess = native.hasFullDiskAccess();
    native.onMenuAction = (a) {
      switch (a) {
        case 'scan':
          scan();
        case 'settings':
          onOpenSettings?.call();
      }
    };
    refreshDisk();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => refreshDisk());
    addListener(_syncMenuBar);
  }

  final NativeServices native;
  final String home = homeDirectory();

  // Navigation
  Screen screen = Screen.dashboard;
  RecipeGroup? group;

  // Scan
  List<CleanItem> items = [];
  Set<String> marked = {};
  bool scanning = false;
  String phase = '';
  String? scanError;
  DateTime? lastScan;
  Duration lastDuration = Duration.zero;
  ProjectUsage usage = ProjectUsage();
  DiskInfo disk = DiskInfo.empty;

  // Cleaning
  bool cleaning = false;
  CleanupResult? lastResult;
  late List<CleanupRecord> history;
  late List<KeepRule> keepRules;

  // Other screens
  SpaceNode? spaceMap;
  bool mapping = false;
  String mapPhase = '';
  List<DuplicateSet>? duplicates;
  bool findingDuplicates = false;
  KeepStrategy keepStrategy = KeepStrategy.leastNested;
  List<BrowserProfile>? profiles;
  bool loadingProfiles = false;

  // Settings
  late List<String> extraFolders;
  late bool onboarded, showMenuBar, menuBarShowsFree;
  bool hasFullDiskAccess = true;

  /// Set by the window so the menu bar and shortcuts can open sheets.
  VoidCallback? onOpenSettings;

  final _historyStore = JsonStore('history');
  final _keepStore = JsonStore('keep-rules');
  final _foldersStore = JsonStore('project-folders');
  final _settingsStore = JsonStore('settings');
  Timer? _timer;

  static CleanupRecord? _tryRecord(Map j) {
    try {
      return CleanupRecord.fromJson(j.cast());
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void go(Screen s, [RecipeGroup? g]) {
    screen = s;
    group = g;
    notifyListeners();
  }

  // MARK: Derived

  Set<RecipeGroup> get visibleGroups => ScanEngine.groupsFor(currentOs);

  List<CleanItem> itemsIn(RecipeGroup g) =>
      items.where((i) => i.group == g).toList()
        ..sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
  int total(RecipeGroup g) =>
      items.where((i) => i.group == g).fold(0, (s, i) => s + i.sizeBytes);
  List<CleanItem> get markedItems =>
      items.where((i) => marked.contains(i.id)).toList();
  int get markedTotal => markedItems.fold(0, (s, i) => s + i.sizeBytes);

  int totalOf(SafetyLevel level) => level == SafetyLevel.manual
      ? items.where((i) => i.safety == level).fold(0, (s, i) => s + i.sizeBytes)
      : items
            .where((i) => i.safety == level && i.isCleanable && !isKept(i))
            .fold(0, (s, i) => s + i.sizeBytes);

  bool isKept(CleanItem item) => keepRules.any((r) => r.itemId == item.id);
  bool canMark(CleanItem item) => item.isCleanable && !isKept(item);

  // MARK: Scan

  void finishOnboarding() {
    onboarded = true;
    _saveSettings();
    hasFullDiskAccess = native.hasFullDiskAccess();
    notifyListeners();
    if (lastScan == null) scan();
  }

  Future<void> scan() async {
    if (scanning) return;
    scanning = true;
    phase = 'Reading your projects';
    scanError = null;
    hasFullDiskAccess = native.hasFullDiskAccess();
    notifyListeners();
    try {
      final result = await ScanEngine.run(
        home: home,
        extraRoots: extraFolders,
        progress: (p) {
          phase = p;
          notifyListeners();
        },
      );
      items = result.items;
      usage = result.usage;
      lastScan = result.date;
      lastDuration = result.duration;
      // Keep marks that still exist; only Safe items are marked at first.
      final ids = {for (final i in items) i.id};
      marked = marked.isEmpty
          ? {
              for (final i in items)
                if (i.safety == SafetyLevel.safe && canMark(i)) i.id,
            }
          : marked.intersection(ids);
    } catch (e) {
      scanError = e.toString();
    } finally {
      scanning = false;
      phase = '';
      notifyListeners();
      refreshDisk();
    }
  }

  Future<void> refreshDisk() async {
    try {
      disk = await native.disk();
      notifyListeners();
    } catch (_) {}
  }

  // MARK: Marking

  void toggle(CleanItem item) {
    if (!canMark(item)) return;
    marked.contains(item.id) ? marked.remove(item.id) : marked.add(item.id);
    notifyListeners();
  }

  void markSafe({required bool includeRedownload, RecipeGroup? inGroup}) {
    final levels = includeRedownload
        ? {SafetyLevel.safe, SafetyLevel.redownload}
        : {SafetyLevel.safe};
    for (final i in items) {
      if (levels.contains(i.safety) &&
          canMark(i) &&
          (inGroup == null || i.group == inGroup)) {
        marked.add(i.id);
      }
    }
    notifyListeners();
  }

  void unmarkAll({RecipeGroup? inGroup}) {
    marked.removeWhere(
      (id) =>
          inGroup == null || items.any((i) => i.id == id && i.group == inGroup),
    );
    notifyListeners();
  }

  void keep(CleanItem item) {
    if (isKept(item)) return;
    keepRules.add(KeepRule(item.id, item.title));
    marked.remove(item.id);
    _keepStore.save([for (final r in keepRules) r.toJson()]);
    notifyListeners();
  }

  void stopKeeping(String id) {
    keepRules.removeWhere((r) => r.itemId == id);
    _keepStore.save([for (final r in keepRules) r.toJson()]);
    notifyListeners();
  }

  // MARK: Cleaning

  /// Apps that should be quit first so they don't recreate or lock files mid-clean.
  Future<List<String>> runningApps(List<CleanItem> items) =>
      native.runningApps({for (final i in items) ...i.appIds}.toList());

  Future<CleanupResult?> clean(List<CleanItem> toClean) async {
    if (cleaning) return null;
    cleaning = true;
    lastResult = null;
    notifyListeners();
    try {
      final result = await Cleaner.clean(toClean, native.trash);
      history.insertAll(0, result.records);
      _saveHistory();
      final failed = {for (final f in result.failures) f.itemId};
      final done = {for (final i in toClean) i.id}.difference(failed);
      items.removeWhere((i) => done.contains(i.id));
      marked.removeAll(done);
      lastResult = result;
      return result;
    } finally {
      cleaning = false;
      notifyListeners();
      refreshDisk();
    }
  }

  /// Returns an error message, or null if everything was put back.
  Future<String?> undo(CleanupRecord record) async {
    try {
      await Cleaner.undo(record);
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      _saveHistory();
      notifyListeners();
      refreshDisk();
    }
  }

  void _saveHistory() =>
      _historyStore.save([for (final r in history.take(500)) r.toJson()]);

  // MARK: Space map, duplicates, profiles

  Future<void> mapHome() async {
    if (mapping) return;
    mapping = true;
    mapPhase = 'Mapping your home folder';
    notifyListeners();
    try {
      spaceMap = await SpaceMapper.map(
        home,
        progress: (n) {
          mapPhase = 'Measuring folder $n';
          notifyListeners();
        },
      );
    } finally {
      mapping = false;
      notifyListeners();
    }
  }

  Future<void> findDuplicates() async {
    if (findingDuplicates) return;
    findingDuplicates = true;
    notifyListeners();
    try {
      duplicates = await DuplicateFinder.find(home);
    } finally {
      findingDuplicates = false;
      notifyListeners();
    }
  }

  Future<CleanupResult?> cleanDuplicates(List<DuplicateFile> files) async {
    final sets = duplicates ?? const [];
    final toClean = [
      for (final f in files)
        duplicateItem(
          f,
          keeperFor(
            sets.firstWhere(
              (s) => s.files.contains(f),
              orElse: () => DuplicateSet('', 0, [f]),
            ),
          ),
        ),
    ];
    final result = await clean(toClean);
    if (result == null) return null;
    final gone = {
      for (final r in result.records)
        for (final e in r.entries) e.original,
    };
    duplicates = [
      for (final s in sets)
        if (s.files.where((f) => !gone.contains(f.path)).length > 1)
          DuplicateSet(
            s.hash,
            s.size,
            s.files.where((f) => !gone.contains(f.path)).toList(),
          ),
    ];
    notifyListeners();
    return result;
  }

  DuplicateFile? keeperFor(DuplicateSet set) =>
      set.files.isEmpty ? null : keepStrategy.keeper(set);

  void setKeepStrategy(KeepStrategy s) {
    keepStrategy = s;
    notifyListeners();
  }

  Future<void> loadProfiles() async {
    if (loadingProfiles) return;
    loadingProfiles = true;
    notifyListeners();
    try {
      profiles = await BrowserProfiles.scan(home);
    } finally {
      loadingProfiles = false;
      notifyListeners();
    }
  }

  // MARK: Folders, access and settings

  Future<void> addFolders() async {
    final picked = await native.pickFolders(
      'Add folders outside your home folder, like an external drive with projects.',
    );
    for (final p in picked) {
      if (!extraFolders.contains(p)) extraFolders.add(p);
    }
    _foldersStore.save(extraFolders);
    notifyListeners();
  }

  void removeFolder(String f) {
    extraFolders.remove(f);
    _foldersStore.save(extraFolders);
    notifyListeners();
  }

  void checkAccess() {
    hasFullDiskAccess = native.hasFullDiskAccess();
    notifyListeners();
  }

  void setMenuBar({bool? visible, bool? showFree}) {
    showMenuBar = visible ?? showMenuBar;
    menuBarShowsFree = showFree ?? menuBarShowsFree;
    _saveSettings();
    notifyListeners();
  }

  void runSetupAgain() {
    onboarded = false;
    notifyListeners();
  }

  void _saveSettings() => _settingsStore.save({
    'onboarded': onboarded,
    'showMenuBarExtra': showMenuBar,
    'menuBarShowsFreeSpace': menuBarShowsFree,
  });

  String? _lastMenu;
  void _syncMenuBar() {
    if (!native.hasMenuBar) return;
    final state = MenuBarState(
      visible: showMenuBar,
      showFree: menuBarShowsFree,
      free: bytes(disk.free),
      total: bytes(disk.total),
      marked: lastScan == null ? '' : bytes(markedTotal),
      scanning: scanning,
    );
    final key = state.toMap().toString();
    if (key == _lastMenu) return;
    _lastMenu = key;
    native.updateMenuBar(state).catchError((_) {});
  }

  static String bytes(int b) => formatBytes(b);
}

/// Gives every widget below it the app state and rebuilds them when it changes.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
