// Quality selector, proposal Q1 «Pastillas»: one pill per quality right
// under «Reproducir», a single tap picks it. A title with only one quality
// shows one information strip instead and asks nothing; its copies stay
// reachable from «Mejor copia ›».
import 'package:flutter/material.dart';

import '../theme/marea_glass.dart';
import '../theme/marea_theme.dart';
import '../theme/marea_tv.dart';
import 'local_library.dart';
import 'version_info.dart';
import 'version_picker.dart';

String _t(BuildContext context, String es, String en) =>
    Localizations.localeOf(context).languageCode == 'es' ? es : en;

/// Quality groups, best first (resolution, then HDR before SDR).
List<List<LocalLibraryItem>> qualityPillGroups(List<LocalLibraryItem> items) {
  final groups = groupedQualityVersions(items);
  int hdr(VersionInfo info) => info.dolbyVision || info.hdr != null ? 1 : 0;
  groups.sort((a, b) {
    final x = versionInfoFor(a.first), y = versionInfoFor(b.first);
    final rank = y.rank.compareTo(x.rank);
    return rank != 0 ? rank : hdr(y).compareTo(hdr(x));
  });
  return groups;
}

class QualityPills extends StatelessWidget {
  const QualityPills({
    super.key,
    required this.versions,
    required this.selected,
    required this.onSelect,
    required this.onShowAll,
    this.actions = const [],
  });

  final List<LocalLibraryItem> versions;
  final LocalLibraryItem selected;
  final ValueChanged<LocalLibraryItem> onSelect;

  /// Opens the full selector with every copy; null while it can't be used.
  final VoidCallback? onShowAll;

  /// Small trailing buttons (technical details, delete).
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final groups = qualityPillGroups(versions);
    final info = versionInfoFor(selected);
    final copies = versions.length;
    if (groups.length <= 1) return _single(context, info, copies);

    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final pills = [
      for (final group in groups)
        _Pill(
          info: versionInfoFor(group.first),
          selected: group.any((v) => v.nzbPath == selected.nzbPath),
          // Keep the chosen copy when its pill is tapped again.
          onTap: () => onSelect(
            group.any((v) => v.nzbPath == selected.nzbPath)
                ? selected
                : group.first,
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pills.length <= 4)
          Row(children: [
            for (var i = 0; i < pills.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: pills[i]),
            ],
          ])
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(children: [
              for (var i = 0; i < pills.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                SizedBox(width: 112, child: pills[i]),
              ],
            ]),
          ),
        const SizedBox(height: 6),
        Row(children: [
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              [
                versionAudioLabel(context, info.audio),
                if (info.atmos) 'Atmos' else if (info.channels != null)
                  info.channels!,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: muted),
            ),
          ),
          TextButton(
            onPressed: onShowAll,
            child: Text(_t(context, 'Ver todas ($copies) ›',
                'See all ($copies) ›')),
          ),
          ...actions,
        ]),
      ],
    );
  }

  Widget _single(BuildContext context, VersionInfo info, int copies) {
    final theme = Theme.of(context);
    final parts = versionSummary(context, info).split(' · ');
    return MareaGlass(
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Row(children: [
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: parts.first,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (parts.length > 1)
                  TextSpan(
                    text: '  ·  ${parts.skip(1).join(' · ')}',
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant),
                  ),
              ]),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Several copies of the one quality: the best plays, the rest
          // stay one tap away.
          if (copies > 1)
            TextButton.icon(
              onPressed: onShowAll,
              style: TextButton.styleFrom(
                  foregroundColor: MareaColors.lagoon),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(_t(context, 'Mejor copia ›', 'Best copy ›')),
            ),
          ...actions,
        ]),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.info,
    required this.selected,
    required this.onTap,
  });

  final VersionInfo info;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    final detail = [
      if (info.dolbyVision) 'DV' else if (info.hdr != null) info.hdr!,
      if (info.sizeBytes != null) formatVersionSize(info.sizeBytes!),
    ].join(' · ');
    final pill = Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? MareaColors.coral.withValues(alpha: 0.16)
            : MareaColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? MareaColors.coral : MareaColors.line,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          // Same height with or without the detail line.
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                info.resolution ?? _t(context, 'Otra', 'Other'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? const Color(0xFFFFB08F)
                      : MareaColors.foam,
                ),
              ),
              if (detail.isNotEmpty)
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 11, color: Color(0xFF9AA3AD)),
                ),
            ]),
          ),
        ),
      ),
    );
    return MareaTv.enabled
        ? MareaFocusHalo(radius: 16, scale: 1.05, child: pill)
        : pill;
  }
}
