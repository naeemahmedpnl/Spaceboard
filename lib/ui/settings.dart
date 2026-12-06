import 'package:flutter/material.dart';

import 'app_state.dart';
import 'theme.dart';

class SettingsDialog extends StatelessWidget {
  const SettingsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Dialog(
      child: SizedBox(
        width: 560,
        height: 560,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
              child: Row(
                children: [
                  const Text(
                    'Settings',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                children: [
                  if (state.native.hasMenuBar) ...[
                    const _Header('Menu bar'),
                    _Group(
                      children: [
                        _Switch(
                          'Show Spaceboard in the menu bar',
                          state.showMenuBar,
                          (v) => state.setMenuBar(visible: v),
                        ),
                        _Switch(
                          'Show free space next to the icon',
                          state.menuBarShowsFree,
                          state.showMenuBar
                              ? (v) => state.setMenuBar(showFree: v)
                              : null,
                        ),
                      ],
                    ),
                  ],
                  const _Header('Project folders'),
                  _Group(
                    children: [
                      for (final f in state.extraFolders)
                        _Line(
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  f,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              TextButton(
                                onPressed: () => state.removeFolder(f),
                                child: const Text('Stop checking this folder'),
                              ),
                            ],
                          ),
                        ),
                      _Line(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton(
                            onPressed: state.addFolders,
                            child: const Text('Add Folder…'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const _Footer(
                    'Spaceboard always checks the folders in your home folder. Add folders outside it, like an external drive with projects.',
                  ),
                  const _Header('Always kept'),
                  _Group(
                    children: [
                      if (state.keepRules.isEmpty)
                        const _Line(
                          child: Text(
                            'Items you choose to always keep show up here.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Palette.secondary,
                            ),
                          ),
                        ),
                      for (final r in state.keepRules)
                        _Line(
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  r.title,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              TextButton(
                                onPressed: () => state.stopKeeping(r.itemId),
                                child: const Text('Stop always keeping'),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const _Header('Access'),
                  _Group(
                    children: [
                      if (state.native.needsFullDiskAccess)
                        _Line(
                          child: Row(
                            children: [
                              Icon(
                                state.hasFullDiskAccess
                                    ? Icons.verified_user_outlined
                                    : Icons.shield_outlined,
                                size: 18,
                                color: state.hasFullDiskAccess
                                    ? const Color(0xFF32D74B)
                                    : const Color(0xFFFF9F0A),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  state.hasFullDiskAccess
                                      ? 'Full Disk Access is on'
                                      : 'Full Disk Access is off',
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              TextButton(
                                onPressed: state.checkAccess,
                                child: const Text('Check Again'),
                              ),
                              OutlinedButton(
                                onPressed:
                                    state.native.openFullDiskAccessSettings,
                                child: const Text('Open Settings'),
                              ),
                            ],
                          ),
                        ),
                      _Line(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.pop(context);
                              state.runSetupAgain();
                            },
                            child: const Text('Run Setup Again'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
  );
}

class _Footer extends StatelessWidget {
  const _Footer(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: Palette.secondary),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => AppCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) const Divider(),
          c,
        ],
      ],
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: child,
  );
}

class _Switch extends StatelessWidget {
  const _Switch(this.title, this.value, this.onChanged);
  final String title;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) => _Line(
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              color: onChanged == null ? Palette.tertiary : Colors.white,
            ),
          ),
        ),
        Transform.scale(
          scale: 0.8,
          child: Switch(value: value, onChanged: onChanged),
        ),
      ],
    ),
  );
}
