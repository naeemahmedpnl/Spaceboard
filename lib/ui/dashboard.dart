import 'package:flutter/material.dart';

import '../core/models.dart';
import 'app_state.dart';
import 'review.dart';
import 'theme.dart';

class DashboardView extends StatelessWidget {
  const DashboardView({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final showAccess =
        state.native.needsFullDiskAccess && !state.hasFullDiskAccess;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1060),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                eyebrow: 'Overview',
                title: Words.yourMachine,
                subtitle: "See what's taking space and decide what to keep.",
              ),
              const SizedBox(height: 20),
              if (state.scanError != null) ...[
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    "The scan didn't finish: ${state.scanError}",
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFFFF9F0A),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (state.lastScan == null) ...[
                const _StartHere(),
                if (showAccess) ...[
                  const SizedBox(height: 16),
                  const AccessBanner(),
                ],
              ] else ...[
                const _DiskStrip(),
                if (showAccess) ...[
                  const SizedBox(height: 16),
                  const AccessBanner(),
                ],
                const SizedBox(height: 16),
                const _QuickWins(),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, c) {
                    final groups = RecipeGroup.values
                        .where((g) => state.total(g) > 0)
                        .toList();
                    final cols = (c.maxWidth / 274).floor().clamp(1, 4);
                    final w = (c.maxWidth - (cols - 1) * 14) / cols;
                    return Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: [
                        for (final g in groups)
                          SizedBox(width: w, child: _GroupCard(g)),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                const _Legend(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The first thing you see before any scan.
class _StartHere extends StatelessWidget {
  const _StartHere();
  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 44),
      child: Row(
        children: [
          Container(
            width: 116,
            height: 116,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF383838), Color(0xFF1F1F1F)],
              ),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: const Color(0x1FFFFFFF)),
            ),
            child: const BoardMark(size: 88),
          ),
          const SizedBox(width: 28),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('Start here'),
                const SizedBox(height: 10),
                const Text(
                  'Find the space your\ndev tools left behind',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Text(
                    'Spaceboard reads your projects to learn which Xcode, Android, Gradle, Flutter and Node versions you actually use, then labels everything else. Nothing is removed until you review it, and everything goes to the ${state.native.trashName} first.',
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: Palette.secondary,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (state.scanning)
                  BusyLine(state.phase)
                else
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: state.scan,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: Text(
                      'Scan My ${Words.machine == 'computer' ? 'Computer' : Words.machine}',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DiskStrip extends StatelessWidget {
  const _DiskStrip();
  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bytes(state.disk.free),
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabular,
                    ),
                  ),
                  Text(
                    'free of ${bytes(state.disk.total)}',
                    style: const TextStyle(color: Palette.secondary),
                  ),
                ],
              ),
              const Spacer(),
              if (state.scanning)
                BusyLine(state.phase)
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FilledButton.icon(
                      onPressed: state.scan,
                      icon: const Icon(Icons.manage_search_rounded, size: 18),
                      label: const Text('Scan Again'),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Scanned ${relativeDate(state.lastScan)} · ${state.usage.projectCount} projects read',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Palette.secondary,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 14),
          DiskMeter(state.disk),
          const SizedBox(height: 14),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              for (final l in SafetyLevel.values)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: l.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(l.title, style: const TextStyle(fontSize: 12)),
                    const SizedBox(width: 6),
                    Text(
                      bytes(state.totalOf(l)),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFeatures: tabular,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class AccessBanner extends StatelessWidget {
  const AccessBanner({super.key});
  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icon(Icons.shield_outlined, size: 26, color: Color(0xFFFF9F0A)),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Full Disk Access is off',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 2),
                Text(
                  'Some items will be missing from the scan. If macOS asks for access to a folder, answer it to continue. Full Disk Access avoids these questions.',
                  style: TextStyle(fontSize: 13, color: Palette.secondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            onPressed: state.native.openFullDiskAccessSettings,
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }
}

class _QuickWins extends StatelessWidget {
  const _QuickWins();
  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Marked to clean',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Palette.secondary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  bytes(state.markedTotal),
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    fontFeatures: tabular,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  state.marked.isEmpty
                      ? 'Nothing marked yet'
                      : '${state.marked.length} items · Files go to the ${state.native.trashName}${state.native.canUndo ? ', and History can put them back.' : '.'}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Palette.secondary,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FilledButton(
                onPressed: state.marked.isEmpty
                    ? null
                    : () => openReviewDialog(context),
                child: const Text('Review Before Cleaning'),
              ),
              const SizedBox(height: 8),
              MenuButton(
                label: 'Mark…',
                items: [
                  (
                    'Mark safe items to clean',
                    () => state.markSafe(includeRedownload: false),
                  ),
                  (
                    'Mark safe and re-download items to clean',
                    () => state.markSafe(includeRedownload: true),
                  ),
                  null,
                  ('Clear all', state.unmarkAll),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard(this.group);
  final RecipeGroup group;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final items = state.itemsIn(group);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(Palette.radius),
        onTap: () => state.go(Screen.group, group),
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GroupGlyph(group, size: 34),
                  const Spacer(),
                  Text(
                    bytes(state.total(group)),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabular,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                group.title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 32,
                child: Text(
                  group.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Palette.secondary,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SafetyBar(items),
              const SizedBox(height: 10),
              Text(
                '${items.length} items · ${items.where((i) => state.marked.contains(i.id)).length} marked',
                style: const TextStyle(fontSize: 11, color: Palette.secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();
  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'What the labels mean',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        const Text(
          'Labels tell you what happens if you clean it. Only Safe items are marked to clean at first.',
          style: TextStyle(fontSize: 13, color: Palette.secondary),
        ),
        const SizedBox(height: 12),
        for (final l in SafetyLevel.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 120,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SafetyBadge(l),
                  ),
                ),
                Expanded(
                  child: Text(l.meaning, style: const TextStyle(fontSize: 13)),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
