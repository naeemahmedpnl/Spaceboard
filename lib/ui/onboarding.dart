import 'package:flutter/material.dart';

import '../core/models.dart';
import 'app_state.dart';
import 'theme.dart';

class OnboardingDialog extends StatefulWidget {
  const OnboardingDialog({super.key});
  @override
  State<OnboardingDialog> createState() => _OnboardingDialogState();
}

class _OnboardingDialogState extends State<OnboardingDialog> {
  int step = 0;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final steps = [
      _welcome(state),
      _labels(),
      _folders(state),
      if (state.native.needsFullDiskAccess) _access(state),
    ];
    final last = step == steps.length - 1;
    return Dialog(
      child: SizedBox(
        width: 620,
        height: 540,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 22, 28, 0),
              child: Row(
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: i <= step
                              ? Palette.accent
                              : const Color(0x1AFFFFFF),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: steps[step],
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  if (step > 0)
                    OutlinedButton(
                      onPressed: () => setState(() => step--),
                      child: const Text('Back'),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      if (last) {
                        Navigator.pop(context);
                        state.finishOnboarding();
                      } else {
                        setState(() => step++);
                      }
                    },
                    child: Text(last ? 'Start Scanning' : 'Continue'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _welcome(AppState state) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const BoardMark(size: 56),
      const SizedBox(height: 18),
      const Text(
        'Welcome to Spaceboard',
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      const Text(
        'Find the space your dev tools left behind.',
        style: TextStyle(fontSize: 17, color: Palette.secondary),
      ),
      const SizedBox(height: 20),
      const _Point(
        icon: Icons.psychology_outlined,
        title: 'Knows your projects',
        text: 'Spaceboard reads your projects to learn which Xcode, Android, Gradle, Flutter and Node versions you actually use, then labels everything else.',
      ),
      _Point(
        icon: Icons.back_hand_outlined,
        title: 'You decide every item',
        text:
            'Scanning never changes anything. Nothing is removed until you review it, and everything goes to the ${state.native.trashName} first.',
      ),
      _Point(
        icon: Icons.lock_outline_rounded,
        title: 'Stays on your ${Words.machine}',
        text: 'No account, no network. Nothing leaves this computer.',
      ),
    ],
  );

  Widget _labels() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Every item gets a label',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      const Text(
        'Labels tell you what happens if you clean it. Only Safe items are marked to clean at first.',
        style: TextStyle(color: Palette.secondary),
      ),
      const SizedBox(height: 16),
      for (final l in SafetyLevel.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 120,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SafetyBadge(l),
                ),
              ),
              Expanded(child: Text(l.meaning)),
            ],
          ),
        ),
    ],
  );

  Widget _folders(AppState state) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Where are your projects?',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      const Text(
        'Spaceboard reads project settings to see which SDKs, Gradle versions and simulators are still in use. It already checks the folders in your home folder.',
        style: TextStyle(color: Palette.secondary),
      ),
      const SizedBox(height: 14),
      AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (state.extraFolders.isEmpty)
              const Text(
                'Only folders in your home folder are checked for projects.',
                style: TextStyle(fontSize: 13, color: Palette.secondary),
              ),
            for (final f in state.extraFolders)
              Row(
                children: [
                  const Icon(
                    Icons.folder_outlined,
                    size: 16,
                    color: Palette.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      f,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Stop checking this folder',
                    onPressed: () => state.removeFolder(f),
                    icon: const Icon(
                      Icons.remove_circle_outline,
                      size: 18,
                      color: Palette.secondary,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: state.addFolders,
        icon: const Icon(Icons.add_rounded, size: 16),
        label: const Text('Add Folder…'),
      ),
      const SizedBox(height: 6),
      const Text(
        'Add folders outside your home folder, like an external drive with projects.',
        style: TextStyle(fontSize: 12, color: Palette.secondary),
      ),
    ],
  );

  Widget _access(AppState state) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Full Disk Access',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      const Text(
        'macOS protects folders like Desktop, Documents, Mail downloads, iPhone backups and chat media. Without Full Disk Access, macOS asks about each one during the scan, and some stay hidden.',
        style: TextStyle(color: Palette.secondary),
      ),
      const SizedBox(height: 14),
      AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              state.hasFullDiskAccess
                  ? Icons.verified_user_rounded
                  : Icons.shield_outlined,
              size: 30,
              color: state.hasFullDiskAccess
                  ? const Color(0xFF32D74B)
                  : const Color(0xFFFF9F0A),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    state.hasFullDiskAccess
                        ? 'Full Disk Access is on'
                        : 'Full Disk Access is off',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    state.hasFullDiskAccess
                        ? 'Spaceboard can see every folder it checks.'
                        : 'Some items will be missing from the scan.',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Palette.secondary,
                    ),
                  ),
                ],
              ),
            ),
            OutlinedButton(
              onPressed: state.checkAccess,
              child: const Text('Check Again'),
            ),
          ],
        ),
      ),
      if (!state.hasFullDiskAccess) ...[
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: state.native.openFullDiskAccessSettings,
          child: const Text('Open Privacy & Security Settings'),
        ),
        const SizedBox(height: 8),
        const Text(
          "1. Turn on Spaceboard (use + if it isn't listed).",
          style: TextStyle(fontSize: 13),
        ),
        const Text(
          '2. If macOS asks, quit and reopen Spaceboard.',
          style: TextStyle(fontSize: 13),
        ),
      ],
      const SizedBox(height: 12),
      const Text(
        'You can skip this. If macOS asks for access to a folder, answer it to continue.',
        style: TextStyle(fontSize: 12, color: Palette.secondary),
      ),
    ],
  );
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title, text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 30, child: Icon(icon, size: 22, color: Palette.accent)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                text,
                style: const TextStyle(color: Palette.secondary, height: 1.35),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
