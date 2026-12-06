import 'package:flutter/material.dart';

import '../core/cleaner.dart';
import '../core/models.dart';
import 'app_state.dart';
import 'theme.dart';

void openReviewDialog(BuildContext context) {
  final state = AppScope.read(context);
  if (state.marked.isEmpty) return;
  showDialog<void>(
    context: context,
    builder: (_) => AppScope(state: state, child: const ReviewDialog()),
  );
}

class ReviewDialog extends StatefulWidget {
  const ReviewDialog({super.key});
  @override
  State<ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<ReviewDialog> {
  CleanupResult? result;
  late Future<List<String>> running;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.read(context);
    running = state.runningApps(state.markedItems);
  }

  @override
  Widget build(BuildContext context) => Dialog(
    child: SizedBox(
      width: 640,
      height: 560,
      child: result != null ? ResultView(result: result!) : _review(context),
    ),
  );

  Widget _review(BuildContext context) {
    final state = AppScope.of(context);
    final trash = state.native.trashName;
    final items = state.markedItems
      ..sort(
        (a, b) => a.safety.index != b.safety.index
            ? a.safety.index.compareTo(b.safety.index)
            : b.sizeBytes.compareTo(a.sizeBytes),
      );
    final permanent = items.where((i) => i.method.isPermanent).toList();

    Future<void> go() async {
      if (permanent.isNotEmpty) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text("Some items can't be undone"),
            content: Text(
              "Simulators and runtimes are removed with Xcode's own tool, not moved to the $trash. Everything else goes to the $trash.",
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => Navigator.pop(c, true),
                child: Text('Clean ${items.length} items'),
              ),
            ],
          ),
        );
        if (ok != true) return;
      }
      final r = await state.clean(items);
      if (mounted && r != null) setState(() => result = r);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Review before cleaning',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                state.native.canUndo
                    ? 'Files go to the $trash, and History can put them back. Space is freed once you empty the $trash.'
                    : 'Files go to the $trash, where you can restore them. Space is freed once you empty the $trash.',
                style: const TextStyle(color: Palette.secondary),
              ),
            ],
          ),
        ),
        FutureBuilder<List<String>>(
          future: running,
          builder: (context, snap) {
            final names = snap.data ?? const [];
            if (names.isEmpty) return const SizedBox.shrink();
            return _Warning(
              icon: Icons.warning_rounded,
              color: const Color(0xFFFF9F0A),
              text:
                  "${names.join(', ')} ${names.length == 1 ? 'is' : 'are'} open. Quit ${names.length == 1 ? 'it' : 'them'} first so ${names.length == 1 ? 'it doesn\'t' : 'they don\'t'} recreate or lock these files mid-clean.",
            );
          },
        ),
        if (permanent.isNotEmpty)
          _Warning(
            icon: Icons.report_outlined,
            color: Colors.redAccent,
            text:
                "${permanent.length} simulator item(s) are removed with Xcode's own tool. This can't be undone.",
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              for (final level in SafetyLevel.values)
                if (items.where((i) => i.safety == level).toList()
                    case final list when list.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 6),
                    child: Row(
                      children: [
                        SafetyBadge(level),
                        const Spacer(),
                        Text(
                          bytes(list.fold(0, (s, i) => s + i.sizeBytes)),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Palette.secondary,
                            fontFeatures: tabular,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final item in list)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  item.recipeTitle,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Palette.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            bytes(item.sizeBytes),
                            style: const TextStyle(fontFeatures: tabular),
                          ),
                          IconButton(
                            tooltip: "Don't clean this",
                            onPressed: state.cleaning
                                ? null
                                : () => state.toggle(item),
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              size: 18,
                              color: Palette.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
            ],
          ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${items.length} items',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Palette.secondary,
                    ),
                  ),
                  Text(
                    bytes(state.markedTotal),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabular,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              TextButton(
                onPressed: state.cleaning ? null : () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              if (state.cleaning)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24),
                  child: Spinner(size: 18),
                )
              else
                FilledButton(
                  onPressed: items.isEmpty ? null : go,
                  child: Text('Move to $trash'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 13, color: color)),
        ),
      ],
    ),
  );
}

class ResultView extends StatelessWidget {
  const ResultView({super.key, required this.result});
  final CleanupResult result;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final ok = result.failures.isEmpty;
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_rounded,
            size: 46,
            color: ok ? const Color(0xFF32D74B) : const Color(0xFFFF9F0A),
          ),
          const SizedBox(height: 12),
          Text(
            bytes(result.freedBytes),
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w700,
              fontFeatures: tabular,
            ),
          ),
          const SizedBox(height: 8),
          if (result.trashedCount > 0)
            Text(
              '${result.trashedCount} items moved to the ${state.native.trashName}. Empty it to free the space.',
              style: const TextStyle(color: Palette.secondary),
            ),
          if (result.permanentCount > 0)
            Text(
              'Removed permanently: ${result.permanentCount} simulator items.',
              style: const TextStyle(color: Palette.secondary),
            ),
          if (!ok) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              constraints: const BoxConstraints(maxHeight: 200),
              decoration: BoxDecoration(
                color: const Color(0x14FF9F0A),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Some items couldn't be changed",
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final f in result.failures)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  f.title,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  f.message,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Palette.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const Spacer(),
          Row(
            children: [
              OutlinedButton(
                onPressed: state.native.openTrash,
                child: Text('Open ${state.native.trashName}'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class HistoryView extends StatelessWidget {
  const HistoryView({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final trash = state.native.trashName;
    String status(CleanupRecord r) {
      if (r.restoredAt != null) return 'Put back ${relativeDate(r.restoredAt)}';
      if (r.permanent) {
        return "Removed with Xcode's own tool. This can't be undone.";
      }
      return r.canUndo
          ? 'Moved to the $trash. You can undo this from History.'
          : 'Moved to the $trash. Restore it from there if you need it.';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: PageHeader(
            eyebrow: 'History',
            title: 'Everything you cleaned',
            subtitle: state.native.canUndo
                ? 'Everything you clean shows up here, with a way to undo it.'
                : 'Everything you clean shows up here.',
          ),
        ),
        const Divider(),
        Expanded(
          child: state.history.isEmpty
              ? EmptyState(
                  icon: Icons.history_rounded,
                  title: 'Nothing cleaned yet',
                  message:
                      'Files go to the $trash, and History lists everything you clean.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 8,
                  ),
                  itemCount: state.history.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, i) {
                    final r = state.history[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Icon(
                              r.permanent
                                  ? Icons.delete_forever_outlined
                                  : r.restoredAt != null
                                  ? Icons.undo_rounded
                                  : Icons.delete_outline_rounded,
                              size: 18,
                              color: r.restoredAt != null
                                  ? const Color(0xFF32D74B)
                                  : Palette.secondary,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  '${r.recipeTitle} · ${shortDateTime(r.date)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Palette.secondary,
                                  ),
                                ),
                                Text(
                                  status(r),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Palette.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            bytes(r.sizeBytes),
                            style: const TextStyle(fontFeatures: tabular),
                          ),
                          if (r.canUndo) ...[
                            const SizedBox(width: 12),
                            OutlinedButton(
                              onPressed: () async {
                                final error = await state.undo(r);
                                if (error != null && context.mounted) {
                                  showDialog<void>(
                                    context: context,
                                    builder: (c) => AlertDialog(
                                      title: const Text("Couldn't undo"),
                                      content: Text(error),
                                      actions: [
                                        FilledButton(
                                          onPressed: () => Navigator.pop(c),
                                          child: const Text('OK'),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                              },
                              child: const Text('Undo'),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
