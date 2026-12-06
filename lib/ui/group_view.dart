import 'package:flutter/material.dart';

import '../core/models.dart';
import 'app_state.dart';
import 'theme.dart';

class GroupView extends StatefulWidget {
  const GroupView({super.key, required this.group});
  final RecipeGroup group;
  @override
  State<GroupView> createState() => _GroupViewState();
}

class _GroupViewState extends State<GroupView> {
  String? selection;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final group = widget.group;
    final items = state.itemsIn(group);
    final sections = <String, List<CleanItem>>{};
    for (final i in items) {
      sections.putIfAbsent(i.recipeTitle, () => []).add(i);
    }
    int sum(List<CleanItem> l) => l.fold(0, (s, i) => s + i.sizeBytes);
    final ordered = sections.entries.toList()
      ..sort((a, b) => sum(b.value).compareTo(sum(a.value)));
    final markedHere = items.where((i) => state.marked.contains(i.id)).toList();
    final selected = items.where((i) => i.id == selection).firstOrNull;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Row(
            children: [
              GroupGlyph(group, size: 50),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow(
                      Words.sectionTitle(group.section),
                      color: group.color,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      group.title,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      group.subtitle,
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
                  Text(
                    bytes(sum(markedHere)),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabular,
                    ),
                  ),
                  Text(
                    markedHere.isEmpty
                        ? 'Nothing marked yet'
                        : '${markedHere.length} marked to clean of ${bytes(state.total(group))}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Palette.secondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              MenuButton(
                label: 'Select',
                icon: Icons.checklist_rounded,
                enabled: items.isNotEmpty,
                items: [
                  (
                    'Mark safe items to clean',
                    () => state.markSafe(
                      includeRedownload: false,
                      inGroup: group,
                    ),
                  ),
                  (
                    'Mark safe and re-download items to clean',
                    () =>
                        state.markSafe(includeRedownload: true, inGroup: group),
                  ),
                  null,
                  ('Clear all', () => state.unmarkAll(inGroup: group)),
                ],
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: items.isEmpty
              ? EmptyState(
                  icon: group.icon,
                  title: 'Nothing found',
                  message: state.lastScan == null
                      ? 'Run a scan from the Overview.'
                      : 'Spaceboard found nothing to clean here.',
                )
              : Row(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          for (final e in ordered) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                              child: Row(
                                children: [
                                  Text(
                                    e.key,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Palette.secondary,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    bytes(sum(e.value)),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Palette.secondary,
                                      fontFeatures: tabular,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            for (final i in e.value)
                              ItemRow(
                                item: i,
                                selected: i.id == selection,
                                onTap: () => setState(
                                  () => selection = selection == i.id
                                      ? null
                                      : i.id,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                    if (selected != null) ...[
                      const VerticalDivider(width: 1, color: Palette.stroke),
                      SizedBox(
                        width: 330,
                        child: ItemInspector(
                          item: selected,
                          onClose: () => setState(() => selection = null),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class ItemRow extends StatelessWidget {
  const ItemRow({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final CleanItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return GestureDetector(
      onSecondaryTapDown: (d) => _contextMenu(context, d.globalPosition),
      child: Material(
        color: selected ? const Color(0x1AFFFFFF) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          hoverColor: const Color(0x0AFFFFFF),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(
              children: [
                Checkbox(
                  value: state.marked.contains(item.id),
                  onChanged: state.canMark(item)
                      ? (_) => state.toggle(item)
                      : null,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.title,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (item.inUse) ...[
                            const SizedBox(width: 6),
                            const Pill(
                              text: 'In use',
                              icon: Icons.verified_rounded,
                              color: Color(0xFF32D74B),
                            ),
                          ],
                          if (state.isKept(item)) ...[
                            const SizedBox(width: 6),
                            const Pill(
                              text: 'Always kept',
                              icon: Icons.push_pin_rounded,
                              color: Palette.accent,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.reason ?? item.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Palette.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                SafetyBadge(item.safety),
                SizedBox(
                  width: 86,
                  child: Text(
                    bytes(item.sizeBytes),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _contextMenu(BuildContext context, Offset at) async {
    final state = AppScope.read(context);
    final kept = state.isKept(item);
    final pick = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        PopupMenuItem(
          value: 'reveal',
          height: 32,
          child: Text('Show in ${state.native.fileManagerName}'),
        ),
        PopupMenuItem(
          value: 'keep',
          height: 32,
          child: Text(kept ? 'Stop always keeping' : 'Always keep this'),
        ),
      ],
    );
    if (pick == 'reveal') state.native.reveal(item.paths);
    if (pick == 'keep') kept ? state.stopKeeping(item.id) : state.keep(item);
  }
}

class ItemInspector extends StatelessWidget {
  const ItemInspector({super.key, required this.item, required this.onClose});
  final CleanItem item;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final method = item.method;
    return ColoredBox(
      color: const Color(0xFF17181B),
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              SafetyBadge(item.safety),
              const Spacer(),
              IconButton(
                onPressed: onClose,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: Palette.secondary,
                ),
                tooltip: 'Close',
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            item.title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            bytes(item.sizeBytes),
            style: const TextStyle(
              fontSize: 16,
              color: Palette.secondary,
              fontFeatures: tabular,
            ),
          ),
          if (item.lastUsed != null)
            Text(
              'Last changed ${relativeDate(item.lastUsed)}',
              style: const TextStyle(fontSize: 12, color: Palette.secondary),
            ),
          const SizedBox(height: 18),
          if (item.reason != null) _Section('Why this label', item.reason!),
          _Section('What it is', item.explanation),
          _Section('When you clean it', item.whenCleaned),
          if (method is ManualCleanup)
            _Section('Clean this from its own app', method.steps),
          if (method.isPermanent)
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: Color(0xFFFF9F0A),
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      "Simulators and runtimes are removed with Xcode's own tool, not moved to the Trash.",
                      style: TextStyle(fontSize: 13, color: Color(0xFFFF9F0A)),
                    ),
                  ),
                ],
              ),
            ),
          if (item.paths.isNotEmpty) ...[
            const Text(
              'Location',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Palette.secondary,
              ),
            ),
            const SizedBox(height: 6),
            for (final p in item.paths.take(8))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: SelectableText(
                  tildePath(p),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontFamily: 'Menlo',
                    color: Color(0xDDFFFFFF),
                  ),
                ),
              ),
            if (item.paths.length > 8)
              Text(
                'and ${item.paths.length - 8} more',
                style: const TextStyle(fontSize: 12, color: Palette.secondary),
              ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () => state.native.reveal(item.paths),
                child: Text('Show in ${state.native.fileManagerName}'),
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 12),
          if (state.canMark(item))
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Marked to clean',
                style: TextStyle(fontSize: 13),
              ),
              value: state.marked.contains(item.id),
              onChanged: (_) => state.toggle(item),
            )
          else if (item.inUse)
            Text(
              'A project or tool on this ${Words.machine} uses it, so it can\'t be marked.',
              style: const TextStyle(fontSize: 13, color: Palette.secondary),
            )
          else if (method.isManual)
            const Text(
              'Spaceboard only shows this. Clean it from its own app so nothing breaks.',
              style: TextStyle(fontSize: 13, color: Palette.secondary),
            ),
          const SizedBox(height: 8),
          if (state.isKept(item))
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () => state.stopKeeping(item.id),
                child: const Text('Stop always keeping'),
              ),
            )
          else if (item.isCleanable) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () => state.keep(item),
                child: const Text('Always keep this'),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Never mark this item to clean, even after a rescan.',
              style: TextStyle(fontSize: 12, color: Palette.secondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.text);
  final String title, text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Palette.secondary,
          ),
        ),
        const SizedBox(height: 4),
        Text(text, style: const TextStyle(fontSize: 13, height: 1.4)),
      ],
    ),
  );
}
