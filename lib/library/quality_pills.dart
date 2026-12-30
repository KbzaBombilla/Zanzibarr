// Quality selector, proposal Q1 «Pastillas»: one pill per quality right
// under «Reproducir», a single tap picks it. A title with only one quality
// shows one information strip instead and asks nothing.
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

  /// Opens the detailed selector with one representative per resolution.
  final VoidCallback? onShowAll;

  /// Small trailing buttons (technical details, delete).
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final groups = qualityPillGroups(versions);
    final heads = [for (final group in groups) group.first];
    final active = heads.where((v) => v.nzbPath == selected.nzbPath).firstOrNull ??
        (heads.isEmpty ? selected : heads.first);
    final info = versionInfoFor(active);
    final count = groups.length;
    if (count <= 1) return _single(context, info);

    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final pills = [
      for (final group in groups)
        MediaQualityPill(
          label: versionInfoFor(group.first).resolution ?? _t(context, 'Otra', 'Other'),
          detail: _qualityPillDetail(versionInfoFor(group.first)),
          selected: group.first.nzbPath == active.nzbPath,
          onTap: () => onSelect(group.first),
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
        LayoutBuilder(builder: (context, constraints) {
          final summary = Text(
            [
              versionAudioLabel(context, info.audio),
              if (info.atmos) 'Atmos' else if (info.channels != null)
                info.channels!,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: muted),
          );
          final controls = [
            TextButton(
              onPressed: onShowAll,
              child: Text(_t(context, 'Elegir calidad ($count) ›',
                  'Choose quality ($count) ›')),
            ),
            ...actions,
          ];
          // Leave each action at its accessible tap target. On narrow
          // windows the row previously overflowed into the trailing controls.
          if (constraints.maxWidth < 480 ||
              MediaQuery.textScalerOf(context).scale(14) > 18) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: summary),
              Wrap(alignment: WrapAlignment.end, children: controls),
            ]);
          }
          return Row(children: [
            const SizedBox(width: 4),
            Expanded(child: summary),
            ...controls,
          ]);
        }),
      ],
    );
  }

  Widget _single(BuildContext context, VersionInfo info) {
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
          ...actions,
        ]),
      ),
    );
  }
}

String _qualityPillDetail(VersionInfo info) => [
  if (info.dolbyVision) 'DV' else if (info.hdr != null) info.hdr!,
  if (info.sizeBytes != null) formatVersionSize(info.sizeBytes!),
].join(' · ');

/// Shared Marea visual treatment for a quality declared by either library
/// or an external source. The caller supplies only verified/announced info.
class MediaQualityPill extends StatelessWidget {
  const MediaQualityPill({
    super.key,
    required this.label,
    required this.detail,
    required this.selected,
    required this.onTap,
    this.autofocus = false,
  });

  final String label;
  final String detail;
  final bool selected;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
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
          autofocus: autofocus,
          onTap: onTap,
          // Same height with or without the detail line.
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                label,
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
