import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/duplicates.dart';
import '../core/fs.dart';
import 'app_state.dart';
import 'review.dart';
import 'theme.dart';

class DuplicatesView extends StatefulWidget {
  const DuplicatesView({super.key});
  @override
  State<DuplicatesView> createState() => _DuplicatesViewState();
}

class _DuplicatesViewState extends State<DuplicatesView> {
  /// Paths of the copies the user chose to move to the Trash.
  Set<String> chosen = {};
  Object? _resetFor;

  /// Marks every copy except the suggested one.
  void _reset(AppState state) {
    chosen = {
      for (final s in state.duplicates ?? const <DuplicateSet>[])
        for (final f in s.files)
          if (f.path != state.keeperFor(s)?.path) f.path,
    };
  }

  /// Never lets every copy of a set be chosen.
  void _toggle(DuplicateFile f, DuplicateSet set, bool on) {
    setState(() {
      if (!on) {
        chosen.remove(f.path);
      } else if (set.files.any(
        (o) => o.path != f.path && !chosen.contains(o.path),
      )) {
        chosen.add(f.path);
      } else {
        SystemSound.play(SystemSoundType.alert);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final sets = state.duplicates ?? const <DuplicateSet>[];
    final key = (state.duplicates, state.keepStrategy);
    if (_resetFor != key) {
      _resetFor = key;
      _reset(state);
    }
    final toTrash = [
      for (final s in sets) ...s.files.where((f) => chosen.contains(f.path)),
    ];
    final folders = DuplicateFinder.folders(currentOs);
    final folderText =
        '${folders.sublist(0, folders.length - 1).join(', ')} and ${folders.last}';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                eyebrow: 'Exact Duplicates',
                title: 'Identical files in your personal folders',
                subtitle:
                    'Files that are byte-for-byte identical to another file in $folderText. Spaceboard always keeps at least one copy of each, and never looks inside code projects or websites, where every file belongs to its project.',
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (state.findingDuplicates)
                    const BusyLine('Looking for duplicates…')
                  else
                    FilledButton.icon(
                      onPressed: state.findDuplicates,
                      icon: const Icon(Icons.file_copy_rounded, size: 16),
                      label: Text(
                        state.duplicates == null
                            ? 'Find Duplicates'
                            : 'Look Again',
                      ),
                    ),
                  const Spacer(),
                  if (sets.isNotEmpty) ...[
                    const Text(
                      'In every set, keep the ',
                      style: TextStyle(fontSize: 13, color: Palette.secondary),
                    ),
                    DropdownButton<KeepStrategy>(
                      value: state.keepStrategy,
                      underline: const SizedBox.shrink(),
                      dropdownColor: const Color(0xFF26272B),
                      style: const TextStyle(fontSize: 13, color: Colors.white),
                      items: [
                        for (final s in KeepStrategy.values)
                          DropdownMenuItem(
                            value: s,
                            child: Text(s.title.toLowerCase()),
                          ),
                      ],
                      onChanged: (s) =>
                          s == null ? null : state.setKeepStrategy(s),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: state.duplicates == null
              ? EmptyState(
                  icon: Icons.file_copy_outlined,
                  title: 'Find files you have twice',
                  message: 'Compares files in $folderText.',
                )
              : sets.isEmpty
              ? const EmptyState(
                  icon: Icons.check_circle_outline_rounded,
                  title: 'No duplicates',
                  message:
                      'No identical files over 1 MB in your personal folders.',
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  children: [
                    for (final set in sets) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                baseName(set.files.first.path),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${set.files.length} × ${bytes(set.size)} · ${bytes(set.extraBytes)} in extra copies',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Palette.secondary,
                                fontFeatures: tabular,
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (final f in set.files)
                        Row(
                          children: [
                            Checkbox(
                              value: chosen.contains(f.path),
                              onChanged: (on) => _toggle(f, set, on ?? false),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tildePath(dirName(f.path)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  if (f.modified != null)
                                    Text(
                                      'Changed ${shortDate(f.modified!)}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Palette.secondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (state.keeperFor(set)?.path == f.path)
                              const Pill(
                                text: 'Suggested copy to keep',
                                icon: Icons.star_rounded,
                                color: Palette.accent,
                              ),
                            IconButton(
                              tooltip:
                                  'Show in ${state.native.fileManagerName}',
                              onPressed: () => state.native.reveal([f.path]),
                              icon: const Icon(
                                Icons.search_rounded,
                                size: 18,
                                color: Palette.secondary,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ],
                ),
        ),
        if (sets.isNotEmpty) ...[
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Text(
                  '${sets.length} sets of identical files · One copy is always kept',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Palette.secondary,
                  ),
                ),
                const Spacer(),
                Text(
                  bytes(toTrash.fold(0, (s, f) => s + f.size)),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontFeatures: tabular,
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: toTrash.isEmpty || state.cleaning
                      ? null
                      : () async {
                          final result = await state.cleanDuplicates(toTrash);
                          if (result != null && context.mounted) {
                            showDialog<void>(
                              context: context,
                              builder: (_) => AppScope(
                                state: state,
                                child: Dialog(
                                  child: SizedBox(
                                    width: 520,
                                    height: 360,
                                    child: ResultView(result: result),
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                  child: Text(
                    'Move ${toTrash.length} Copies to the ${state.native.trashName}',
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
