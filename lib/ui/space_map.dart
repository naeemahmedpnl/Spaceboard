import 'package:flutter/material.dart';

import '../core/space_map.dart';
import 'app_state.dart';
import 'theme.dart';

class SpaceMapView extends StatefulWidget {
  const SpaceMapView({super.key});
  @override
  State<SpaceMapView> createState() => _SpaceMapViewState();
}

class _SpaceMapViewState extends State<SpaceMapView> {
  SpaceNode? current, selected, _root;

  void _open(SpaceNode n) {
    if (n.isFolder && n.children.isNotEmpty) {
      setState(() {
        current = n;
        selected = null;
      });
    } else {
      setState(() => selected = n);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final root = state.spaceMap;
    if (!identical(root, _root)) {
      _root = root;
      current = null;
      selected = null;
    }
    if (root == null) return _intro(state);
    final node = current ?? root;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (i, n) in node.trail.indexed) ...[
                        if (i > 0)
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: Palette.tertiary,
                          ),
                        TextButton(
                          onPressed: () => setState(() {
                            current = n;
                            selected = null;
                          }),
                          child: Text(n.name),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Text(
                bytes(node.size),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontFeatures: tabular,
                ),
              ),
              const SizedBox(width: 12),
              state.mapping
                  ? BusyLine(state.mapPhase)
                  : OutlinedButton.icon(
                      onPressed: state.mapHome,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Map Again'),
                    ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _Treemap(
                    node: node,
                    selected: selected,
                    onSelect: (n) => setState(() => selected = n),
                    onOpen: _open,
                  ),
                ),
              ),
              const VerticalDivider(width: 1, color: Palette.stroke),
              SizedBox(
                width: 300,
                child: _SidePanel(node: selected ?? node, onPick: _open),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _intro(AppState state) => SingleChildScrollView(
    padding: const EdgeInsets.all(28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageHeader(
          eyebrow: 'Space Map',
          title: 'Every folder in your home',
          subtitle: 'The Space Map measures every folder in your home and shows it as tiles: the bigger the tile, the more space it takes. Mapping only reads; it never changes anything.',
        ),
        const SizedBox(height: 20),
        AppCard(
          child: state.mapping
              ? Row(
                  children: [
                    const Spinner(size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Mapping your home folder',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const Text(
                            'Reading every folder in your home. Large homes take a minute or two.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Palette.secondary,
                            ),
                          ),
                          Text(
                            state.mapPhase,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Palette.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FilledButton.icon(
                      onPressed: state.mapHome,
                      icon: const Icon(Icons.dashboard_rounded, size: 18),
                      label: const Text('Map My Home Folder'),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Outside your home folder: the operating system, installed apps, other users and system snapshots. Spaceboard maps your home folder only.',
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
  );
}

class _Treemap extends StatelessWidget {
  const _Treemap({
    required this.node,
    required this.selected,
    required this.onSelect,
    required this.onOpen,
  });
  final SpaceNode node;
  final SpaceNode? selected;
  final ValueChanged<SpaceNode> onSelect, onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final kids = node.children.where((k) => k.size > 0).toList();
      final rects = treemapLayout([
        for (final k in kids) k.size.toDouble(),
      ], TreeRect(0, 0, c.maxWidth, c.maxHeight));
      return Stack(
        children: [
          for (final (i, k) in kids.indexed)
            Positioned(
              left: rects[i].x,
              top: rects[i].y,
              width: (rects[i].w - 3).clamp(0, double.infinity),
              height: (rects[i].h - 3).clamp(0, double.infinity),
              child: Tooltip(
                message: '${k.name} — ${bytes(k.size)}',
                child: GestureDetector(
                  onTap: () => onSelect(k),
                  onDoubleTap: () => onOpen(k),
                  child: _Tile(
                    node: k,
                    color: k.smallItemsCount > 0
                        ? const Color(0x598E8E93)
                        : Palette.tiles[i % Palette.tiles.length],
                    selected: identical(selected, k),
                    w: rects[i].w,
                    h: rects[i].h,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.node,
    required this.color,
    required this.selected,
    required this.w,
    required this.h,
  });
  final SpaceNode node;
  final Color color;
  final bool selected;
  final double w, h;

  @override
  Widget build(BuildContext context) {
    final a = node.isFolder ? 0.9 : 0.65;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: a),
            Color.lerp(color, Colors.black, 0.18)!.withValues(alpha: a),
          ],
        ),
        border: selected ? Border.all(color: Colors.white, width: 2.5) : null,
      ),
      padding: const EdgeInsets.all(6),
      clipBehavior: Clip.hardEdge,
      child: w > 60 && h > 36
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (node.isFolder)
                      const Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: Icon(
                          Icons.folder_rounded,
                          size: 11,
                          color: Colors.white,
                        ),
                      ),
                    Flexible(
                      child: Text(
                        node.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                if (h > 54)
                  Text(
                    bytes(node.size),
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xD9FFFFFF),
                      fontFeatures: tabular,
                    ),
                  ),
              ],
            )
          : null,
    );
  }
}

class _SidePanel extends StatelessWidget {
  const _SidePanel({required this.node, required this.onPick});
  final SpaceNode node;
  final ValueChanged<SpaceNode> onPick;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final path = node.path;
    final kind = node.smallItemsCount > 0
        ? '${node.smallItemsCount} items too small to show on their own.'
        : node.isPackage
        ? 'An app or library that shows as one file.'
        : node.isFolder
        ? 'Folder. Double-click its tile to look inside.'
        : 'File';
    final hasItems =
        path != null &&
        state.items.any((i) => i.paths.any((p) => p.startsWith(path)));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            node.name,
            maxLines: 2,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            bytes(node.size),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              fontFeatures: tabular,
            ),
          ),
          Text(
            kind,
            style: const TextStyle(fontSize: 12, color: Palette.secondary),
          ),
          if (hasItems) ...[
            const SizedBox(height: 8),
            const Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 14,
                  color: Palette.accent,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Spaceboard found things to clean in here',
                    style: TextStyle(fontSize: 12, color: Palette.accent),
                  ),
                ),
              ],
            ),
          ],
          if (path != null) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => state.native.reveal([path]),
              child: Text('Show in ${state.native.fileManagerName}'),
            ),
          ],
          const SizedBox(height: 10),
          const Divider(),
          Expanded(
            child: ListView(
              children: [
                for (final c in node.children)
                  InkWell(
                    onTap: () => onPick(c),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 4,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            c.isFolder
                                ? Icons.folder_outlined
                                : c.isPackage
                                ? Icons.apps_rounded
                                : Icons.description_outlined,
                            size: 16,
                            color: Palette.secondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          Text(
                            bytes(c.size),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Palette.secondary,
                              fontFeatures: tabular,
                            ),
                          ),
                        ],
                      ),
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
