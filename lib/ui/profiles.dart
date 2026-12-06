import 'package:flutter/material.dart';

import '../core/browser_profiles.dart';
import 'app_state.dart';
import 'theme.dart';

class BrowserProfilesView extends StatefulWidget {
  const BrowserProfilesView({super.key});
  @override
  State<BrowserProfilesView> createState() => _BrowserProfilesViewState();
}

class _BrowserProfilesViewState extends State<BrowserProfilesView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = AppScope.read(context);
      if (state.profiles == null) state.loadProfiles();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final profiles = state.profiles;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageHeader(
                eyebrow: 'Browser Profiles',
                title: 'What your browser profiles hold',
                subtitle: "See which browser profiles take space and what's inside them.",
              ),
              const SizedBox(height: 18),
              if (state.loadingProfiles)
                const BusyLine(
                  'Reading Chrome, Brave, Edge, Arc, Vivaldi and Firefox.',
                )
              else
                FilledButton.icon(
                  onPressed: state.loadProfiles,
                  icon: const Icon(Icons.switch_account_rounded, size: 16),
                  label: Text(
                    profiles == null ? 'Measure Profiles' : 'Measure Again',
                  ),
                ),
              const SizedBox(height: 18),
              if (profiles != null && profiles.isEmpty)
                const AppCard(
                  child: EmptyState(
                    icon: Icons.switch_account_outlined,
                    title: 'No browser profiles',
                    message: 'No Chromium or Firefox profiles were found.',
                  ),
                ),
              for (final p in profiles ?? const <BrowserProfile>[])
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _ProfileCard(p),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard(this.profile);
  final BrowserProfile profile;

  static Color color(ProfilePartKind k) => switch (k) {
    ProfilePartKind.cache => const Color(0xFF32D74B),
    ProfilePartKind.siteData => const Color(0xFFFF9F0A),
    ProfilePartKind.extensions => Palette.accent,
    ProfilePartKind.history => const Color(0xFF0A84FF),
    ProfilePartKind.other => const Color(0xFF8E8E93),
  };

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final parts = profile.parts.where((p) => p.size > 0).toList();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${profile.browser} · ${profile.name}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      profile.email ?? profile.folder,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Palette.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                bytes(profile.size),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontFeatures: tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SplitBar(
            parts: [for (final p in parts) (color(p.kind), p.size)],
            height: 8,
          ),
          const SizedBox(height: 12),
          for (final p in parts)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color(p.kind),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 210,
                    child: Text(
                      p.kind.title,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      p.kind.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Palette.secondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    bytes(p.size),
                    style: const TextStyle(fontSize: 13, fontFeatures: tabular),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  "Website files are cleaned from Apps & Browsers in the sidebar. To free all of it, remove this profile from ${profile.browser}'s profile menu.",
                  style: const TextStyle(
                    fontSize: 12,
                    color: Palette.secondary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: () => state.native.reveal([profile.path]),
                child: Text('Show in ${state.native.fileManagerName}'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
