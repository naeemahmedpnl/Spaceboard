/// The window: sidebar on the left, the chosen screen on the right, menus and shortcuts.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/fs.dart';
import '../core/models.dart';
import 'app_state.dart';
import 'dashboard.dart';
import 'duplicates.dart';
import 'group_view.dart';
import 'onboarding.dart';
import 'profiles.dart';
import 'review.dart';
import 'settings.dart';
import 'space_map.dart';
import 'theme.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  bool _onboardingOpen = false, _settingsOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.read(context).onOpenSettings = openSettings;
  }

  void openReview() => openReviewDialog(context);

  Future<void> openSettings() async {
    if (_settingsOpen) return;
    _settingsOpen = true;
    final state = AppScope.read(context);
    await showDialog<void>(
      context: context,
      builder: (_) => AppScope(state: state, child: const SettingsDialog()),
    );
    _settingsOpen = false;
  }

  void _maybeOnboard(AppState state) {
    if (state.onboarded || _onboardingOpen) return;
    _onboardingOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AppScope(state: state, child: const OnboardingDialog()),
      );
      _onboardingOpen = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    _maybeOnboard(state);
    final body = Row(
      children: [
        const SizedBox(width: 250, child: Sidebar()),
        const VerticalDivider(width: 1, color: Palette.stroke),
        Expanded(
          child: Column(
            children: [
              _TopBar(onReview: openReview),
              const Divider(),
              Expanded(child: _content(state)),
            ],
          ),
        ),
      ],
    );

    final shortcuts = <ShortcutActivator, VoidCallback>{
      SingleActivator(
        LogicalKeyboardKey.keyR,
        meta: currentOs == Os.macos,
        control: currentOs != Os.macos,
      ): state.scan,
      SingleActivator(
        LogicalKeyboardKey.enter,
        meta: currentOs == Os.macos,
        control: currentOs != Os.macos,
      ): openReview,
      SingleActivator(
        LogicalKeyboardKey.comma,
        meta: currentOs == Os.macos,
        control: currentOs != Os.macos,
      ): openSettings,
    };

    if (currentOs != Os.macos) {
      return CallbackShortcuts(
        bindings: shortcuts,
        child: Focus(autofocus: true, child: body),
      );
    }
    return PlatformMenuBar(
      menus: [
        PlatformMenu(
          label: 'Spaceboard',
          menus: [
            PlatformMenuItemGroup(
              members: [
                if (PlatformProvidedMenuItem.hasMenu(
                  PlatformProvidedMenuItemType.about,
                ))
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.about,
                  ),
              ],
            ),
            PlatformMenuItemGroup(
              members: [
                PlatformMenuItem(
                  label: 'Settings…',
                  shortcut: const SingleActivator(
                    LogicalKeyboardKey.comma,
                    meta: true,
                  ),
                  onSelected: openSettings,
                ),
              ],
            ),
            const PlatformMenuItemGroup(
              members: [
                PlatformProvidedMenuItem(
                  type: PlatformProvidedMenuItemType.hide,
                ),
                PlatformProvidedMenuItem(
                  type: PlatformProvidedMenuItemType.hideOtherApplications,
                ),
                PlatformProvidedMenuItem(
                  type: PlatformProvidedMenuItemType.showAllApplications,
                ),
              ],
            ),
            const PlatformProvidedMenuItem(
              type: PlatformProvidedMenuItemType.quit,
            ),
          ],
        ),
        PlatformMenu(
          label: 'File',
          menus: [
            PlatformMenuItem(
              label: state.scanning ? 'Scanning…' : 'Scan',
              shortcut: const SingleActivator(
                LogicalKeyboardKey.keyR,
                meta: true,
              ),
              onSelected: state.scanning ? null : state.scan,
            ),
            PlatformMenuItem(
              label: 'Review Before Cleaning…',
              shortcut: const SingleActivator(
                LogicalKeyboardKey.enter,
                meta: true,
              ),
              onSelected: state.marked.isEmpty ? null : openReview,
            ),
          ],
        ),
        const PlatformMenu(
          label: 'Window',
          menus: [
            PlatformProvidedMenuItem(
              type: PlatformProvidedMenuItemType.minimizeWindow,
            ),
            PlatformProvidedMenuItem(
              type: PlatformProvidedMenuItemType.zoomWindow,
            ),
            PlatformProvidedMenuItem(
              type: PlatformProvidedMenuItemType.toggleFullScreen,
            ),
          ],
        ),
      ],
      child: body,
    );
  }

  Widget _content(AppState state) => switch (state.screen) {
    Screen.dashboard => const DashboardView(),
    Screen.group => GroupView(
      group: state.group ?? RecipeGroup.xcode,
      key: ValueKey(state.group),
    ),
    Screen.spaceMap => const SpaceMapView(),
    Screen.duplicates => const DuplicatesView(),
    Screen.profiles => const BrowserProfilesView(),
    Screen.history => const HistoryView(),
  };
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onReview});
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final title = switch (state.screen) {
      Screen.dashboard => 'Overview',
      Screen.group => state.group?.title ?? '',
      Screen.spaceMap => 'Space Map',
      Screen.duplicates => 'Duplicates',
      Screen.profiles => 'Browser Profiles',
      Screen.history => 'History',
    };
    return SizedBox(
      height: 46,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            if (state.scanning) ...[
              BusyLine(state.phase),
              const SizedBox(width: 14),
            ],
            if (state.lastScan != null && !state.scanning)
              IconButton(
                tooltip: 'Scan again',
                onPressed: state.scan,
                icon: const Icon(
                  Icons.refresh_rounded,
                  size: 18,
                  color: Palette.secondary,
                ),
              ),
            const SizedBox(width: 4),
            OutlinedButton.icon(
              onPressed: state.marked.isEmpty ? null : onReview,
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: Text(
                state.marked.isEmpty
                    ? 'Review'
                    : 'Review ${bytes(state.markedTotal)}',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Sidebar extends StatelessWidget {
  const Sidebar({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final groups = state.visibleGroups;
    return ColoredBox(
      color: Palette.sidebar,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 4, 8, 12),
                  child: Row(
                    children: [
                      BoardMark(size: 28),
                      SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Spaceboard',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          _StaysLine(),
                        ],
                      ),
                    ],
                  ),
                ),
                _Row(
                  icon: Icons.grid_view_rounded,
                  iconColor: Palette.accent,
                  title: 'Overview',
                  selected: state.screen == Screen.dashboard,
                  onTap: () => state.go(Screen.dashboard),
                ),
                for (final section in GroupSection.values) ...[
                  _SectionTitle(Words.sectionTitle(section)),
                  for (final g in RecipeGroup.values.where(
                    (g) => g.section == section && groups.contains(g),
                  ))
                    _Row(
                      icon: g.icon,
                      iconColor: g.color,
                      title: g.title,
                      trailing: state.total(g) > 0
                          ? bytes(state.total(g))
                          : null,
                      selected:
                          state.screen == Screen.group && state.group == g,
                      onTap: () => state.go(Screen.group, g),
                    ),
                ],
                const _SectionTitle('Tools'),
                for (final (title, icon, screen) in [
                  ('Space Map', Icons.dashboard_rounded, Screen.spaceMap),
                  ('Duplicates', Icons.file_copy_rounded, Screen.duplicates),
                  (
                    'Browser Profiles',
                    Icons.switch_account_rounded,
                    Screen.profiles,
                  ),
                  ('History', Icons.history_rounded, Screen.history),
                ])
                  _Row(
                    icon: icon,
                    iconColor: Palette.tool,
                    title: title,
                    selected: state.screen == screen,
                    onTap: () => state.go(screen),
                  ),
              ],
            ),
          ),
          const _DiskFooter(),
        ],
      ),
    );
  }
}

class _StaysLine extends StatelessWidget {
  const _StaysLine();
  @override
  Widget build(BuildContext context) => Text(
    'Stays on your ${Words.machine}',
    style: const TextStyle(fontSize: 11, color: Palette.secondary),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 16, 10, 4),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: Palette.tertiary,
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.trailing,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? trailing;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 1),
    child: Material(
      color: selected ? const Color(0x1FFFFFFF) : Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        hoverColor: const Color(0x0DFFFFFF),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (trailing != null)
                Text(
                  trailing!,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Palette.secondary,
                    fontFeatures: tabular,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DiskFooter extends StatelessWidget {
  const _DiskFooter();
  @override
  Widget build(BuildContext context) {
    final disk = AppScope.of(context).disk;
    return Container(
      margin: const EdgeInsets.all(10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Palette.card,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                Words.diskName,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
              const Spacer(),
              Text(
                '${(disk.usedFraction * 100).round()}%',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  fontFeatures: tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          DiskMeter(disk, height: 5),
          const SizedBox(height: 6),
          Text(
            '${bytes(disk.free)} free of ${bytes(disk.total)}',
            style: const TextStyle(
              fontSize: 10.5,
              color: Palette.secondary,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}
