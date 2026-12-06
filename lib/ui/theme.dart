/// Colours, icons and the small shared widgets every screen uses.
library;

import 'package:flutter/material.dart';

import '../core/fs.dart';
import '../core/models.dart';
import '../platform/native.dart';

class Palette {
  static const accent = Color(0xFFED6B4A);
  static const canvas = Color(0xFF131417);
  static const sidebar = Color(0xFF1A1B1F);
  static const card = Color(0x0DFFFFFF);
  static const stroke = Color(0x14FFFFFF);
  static const secondary = Color(0x99FFFFFF);
  static const tertiary = Color(0x59FFFFFF);
  static const tool = Color(0xFF7399F2);
  static const radius = 14.0;

  static const tiles = [
    Color(0xFF6B66F2),
    Color(0xFF339EDB),
    Color(0xFF29B39E),
    Color(0xFFF29E38),
    Color(0xFFE6617A),
    Color(0xFF9E73D9),
    Color(0xFF73A84D),
    Color(0xFFD9804D),
  ];
}

/// Words that change with the operating system.
class Words {
  static String get machine => switch (currentOs) {
    Os.macos => 'Mac',
    Os.windows => 'PC',
    Os.linux => 'computer',
  };
  static String get yourMachine =>
      'Your ${currentOs == Os.linux ? 'Computer' : machine}';
  static String get diskName => switch (currentOs) {
    Os.macos => 'MACINTOSH HD',
    Os.windows => 'LOCAL DISK',
    Os.linux => 'HOME DISK',
  };
  static String sectionTitle(GroupSection s) =>
      s == GroupSection.computer ? yourMachine : s.title;
}

extension GroupLook on RecipeGroup {
  Color get color => switch (this) {
    RecipeGroup.xcode => const Color(0xFF4D8CFA),
    RecipeGroup.android => const Color(0xFF5CC773),
    RecipeGroup.gradle => const Color(0xFF33B8BF),
    RecipeGroup.flutter => const Color(0xFF8C73FA),
    RecipeGroup.node => const Color(0xFFF2C740),
    RecipeGroup.packages => const Color(0xFFCC66D9),
    RecipeGroup.apps => const Color(0xFFF26680),
    RecipeGroup.large => const Color(0xFFF2804D),
    RecipeGroup.system => const Color(0xFFA6A6A6),
  };

  IconData get icon => switch (this) {
    RecipeGroup.xcode => Icons.handyman_rounded,
    RecipeGroup.android => Icons.phone_android_rounded,
    RecipeGroup.gradle => Icons.view_in_ar_rounded,
    RecipeGroup.flutter => Icons.flutter_dash_rounded,
    RecipeGroup.node => Icons.data_object_rounded,
    RecipeGroup.packages => Icons.inventory_2_rounded,
    RecipeGroup.apps => Icons.web_rounded,
    RecipeGroup.large => Icons.folder_zip_rounded,
    RecipeGroup.system => Icons.settings_suggest_rounded,
  };
}

extension SafetyLook on SafetyLevel {
  Color get color => switch (this) {
    SafetyLevel.safe => const Color(0xFF32D74B),
    SafetyLevel.redownload => const Color(0xFF0A84FF),
    SafetyLevel.review => const Color(0xFFFF9F0A),
    SafetyLevel.manual => const Color(0xFF98989D),
  };

  IconData get icon => switch (this) {
    SafetyLevel.safe => Icons.verified_user_outlined,
    SafetyLevel.redownload => Icons.download_for_offline_outlined,
    SafetyLevel.review => Icons.visibility_outlined,
    SafetyLevel.manual => Icons.back_hand_outlined,
  };
}

String bytes(int b) => formatBytes(b);

const tabular = [FontFeature.tabularFigures()];

String relativeDate(DateTime? d) {
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  String ago(int n, String unit) => '$n $unit${n == 1 ? '' : 's'} ago';
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return ago(diff.inMinutes, 'minute');
  if (diff.inHours < 24) return ago(diff.inHours, 'hour');
  if (diff.inDays < 30) return ago(diff.inDays, 'day');
  if (diff.inDays < 365) return ago(diff.inDays ~/ 30, 'month');
  return ago(diff.inDays ~/ 365, 'year');
}

String shortDateTime(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${months[d.month - 1]} ${d.day}, ${d.year} at $h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

String shortDate(DateTime d) => shortDateTime(d).split(' at ').first;

String tildePath(String p) {
  final home = homeDirectory();
  return p.startsWith(home) ? '~${p.substring(home.length)}' : p;
}

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Palette.accent,
      brightness: Brightness.dark,
      primary: Palette.accent,
      surface: Palette.canvas,
    ),
    scaffoldBackgroundColor: Palette.canvas,
    visualDensity: VisualDensity.compact,
    splashFactory: NoSplash.splashFactory,
  );
  return base.copyWith(
    dividerTheme: const DividerThemeData(
      color: Palette.stroke,
      thickness: 1,
      space: 1,
    ),
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 600),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Palette.accent : null,
      ),
      side: const BorderSide(color: Palette.tertiary, width: 1.4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Palette.accent,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Color(0x26FFFFFF)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        textStyle: const TextStyle(fontSize: 13),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Palette.accent,
        textStyle: const TextStyle(fontSize: 13),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: const Color(0xFF26272B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Palette.stroke),
      ),
      textStyle: const TextStyle(fontSize: 13, color: Colors.white),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: const Color(0xFF1E1F23),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Palette.stroke),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Palette.accent
            : const Color(0x33FFFFFF),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Palette.accent,
    ),
  );
}

// MARK: Shared pieces

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? Palette.card,
      borderRadius: BorderRadius.circular(Palette.radius),
      border: Border.all(color: Palette.stroke),
    ),
    child: child,
  );
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
  });
  final String eyebrow, title, subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Eyebrow(eyebrow),
      const SizedBox(height: 6),
      Text(
        title,
        style: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        subtitle,
        style: const TextStyle(
          fontSize: 14,
          color: Palette.secondary,
          height: 1.35,
        ),
      ),
    ],
  );
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color = Palette.accent});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.3,
      color: color,
    ),
  );
}

class SafetyBadge extends StatelessWidget {
  const SafetyBadge(this.level, {super.key});
  final SafetyLevel level;
  @override
  Widget build(BuildContext context) => Pill(
    text: level.title,
    icon: level.icon,
    color: level.color,
    strong: true,
  );
}

class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.text,
    required this.icon,
    this.color = Palette.secondary,
    this.strong = false,
  });
  final String text;
  final IconData icon;
  final Color color;
  final bool strong;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: strong ? 8 : 7,
      vertical: strong ? 3 : 2,
    ),
    decoration: BoxDecoration(
      color: color.withValues(alpha: strong ? 0.13 : 0.1),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            color: color,
            fontWeight: strong ? FontWeight.w500 : FontWeight.w400,
          ),
        ),
      ],
    ),
  );
}

/// A horizontal bar split into coloured parts.
class SplitBar extends StatelessWidget {
  const SplitBar({super.key, required this.parts, this.height = 6});
  final List<(Color, int)> parts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final visible = parts.where((p) => p.$2 > 0).toList();
    final total = visible.fold<int>(0, (s, p) => s + p.$2);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: const Color(0x0FFFFFFF),
        child: total == 0
            ? null
            : Row(
                children: [
                  for (var i = 0; i < visible.length; i++) ...[
                    if (i > 0) const SizedBox(width: 2),
                    Expanded(
                      flex: (visible[i].$2 * 1000 ~/ total).clamp(1, 1000),
                      child: Container(
                        color: visible[i].$1.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class SafetyBar extends StatelessWidget {
  const SafetyBar(this.items, {super.key});
  final List<CleanItem> items;
  @override
  Widget build(BuildContext context) => SplitBar(
    parts: [
      for (final l in SafetyLevel.values)
        (
          l.color,
          items
              .where((i) => i.safety == l)
              .fold<int>(0, (s, i) => s + i.sizeBytes),
        ),
    ],
  );
}

class DiskMeter extends StatelessWidget {
  const DiskMeter(this.disk, {super.key, this.height = 12});
  final DiskInfo disk;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height),
    child: Container(
      height: height,
      color: const Color(0x14FFFFFF),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: disk.usedFraction.clamp(0, 1),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height),
            gradient: LinearGradient(
              colors: [
                Palette.accent,
                disk.usedFraction > 0.9
                    ? Colors.red
                    : Palette.accent.withValues(alpha: 0.7),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });
  final IconData icon;
  final String title, message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(40),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 38, color: Palette.accent.withValues(alpha: 0.8)),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Palette.secondary, height: 1.35),
            ),
          ),
        ],
      ),
    ),
  );
}

class GroupGlyph extends StatelessWidget {
  const GroupGlyph(this.group, {super.key, this.size = 44});
  final RecipeGroup group;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: group.color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(size * 0.25),
    ),
    child: Icon(group.icon, size: size * 0.5, color: group.color),
  );
}

class Spinner extends StatelessWidget {
  const Spinner({super.key, this.size = 14});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: const CircularProgressIndicator(strokeWidth: 2),
  );
}

class BusyLine extends StatelessWidget {
  const BusyLine(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Spinner(),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          text,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Palette.secondary, fontSize: 13),
        ),
      ),
    ],
  );
}

/// A button that opens a small menu, like SwiftUI's Menu.
class MenuButton extends StatelessWidget {
  const MenuButton({
    super.key,
    required this.label,
    this.icon,
    required this.items,
    this.enabled = true,
  });
  final String label;
  final IconData? icon;
  final List<(String, VoidCallback)?> items;
  final bool enabled;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    style: MenuStyle(
      backgroundColor: const WidgetStatePropertyAll(Color(0xFF26272B)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: Palette.stroke),
        ),
      ),
    ),
    menuChildren: [
      for (final i in items)
        i == null
            ? const Divider(height: 9)
            : MenuItemButton(
                onPressed: i.$2,
                child: Text(i.$1, style: const TextStyle(fontSize: 13)),
              ),
    ],
    builder: (context, controller, _) => OutlinedButton.icon(
      onPressed: enabled
          ? () => controller.isOpen ? controller.close() : controller.open()
          : null,
      icon: Icon(icon ?? Icons.expand_more, size: 16),
      label: Text(label),
    ),
  );
}

/// The app mark: tiles of different sizes, like the Space Map, with one empty slot waiting to be freed.
class BoardMark extends StatelessWidget {
  const BoardMark({super.key, this.size = 28});
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _BoardMarkPainter());
}

class _BoardMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width, gap = s * 0.07, r = Radius.circular(s * 0.09);
    final big = s * 0.55, small = s - big - gap;
    void tile(Color c, double x, double y, double w, double h) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), r),
          Paint()..color = c,
        );
    tile(Palette.accent, 0, 0, big, big);
    tile(const Color(0xFFF5BF4D), big + gap, 0, small, big * 0.55);
    tile(
      const Color(0xFF4DBF8C),
      big + gap,
      big * 0.55 + gap,
      (small - gap) / 2,
      big * 0.45 - gap,
    );
    tile(
      const Color(0xFF8C73FA),
      big + gap + (small + gap) / 2,
      big * 0.55 + gap,
      (small - gap) / 2,
      big * 0.45 - gap,
    );
    tile(const Color(0xFF4D8CFA), 0, big + gap, s * 0.3, s - big - gap);
    // Dashed outline for the empty slot.
    final rect = Rect.fromLTWH(
      s * 0.3 + gap,
      big + gap,
      s - s * 0.3 - gap,
      s - big - gap,
    ).deflate(s * 0.0125);
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect, r));
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.025).clamp(1, 10);
    final dash = s * 0.05;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += dash * 2) {
        canvas.drawPath(m.extractPath(d, (d + dash).clamp(0, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
