// Version selector, proposal B1 "Tarjetas": a bottom sheet with one card per
// version (big resolution, extras as chips, audio and size, and a badge that
// says why to pick it). Shared by movies and episodes.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/marea_theme.dart';
import 'local_library.dart';
import 'cloud_library.dart';
import 'version_info.dart';

String _t(BuildContext context, String es, String en) =>
    Localizations.localeOf(context).languageCode == 'es' ? es : en;

/// Best resolution the device plays comfortably: 1080p on phones, 4K on
/// TVs and computers.
int deviceMaxRank() => switch (defaultTargetPlatform) {
  TargetPlatform.iOS || TargetPlatform.android => 3,
  _ => 4,
};

String versionAudioLabel(BuildContext context, VersionAudio audio) =>
    switch (audio) {
      VersionAudio.castellano => 'Castellano',
      VersionAudio.latino => _t(context, 'Español latino', 'Latin Spanish'),
      VersionAudio.dual => _t(
        context,
        'Dual: castellano + original',
        'Dual: Spanish + original',
      ),
      VersionAudio.multi => _t(context, 'Multiidioma', 'Multi-language'),
      VersionAudio.vose => _t(
        context,
        'V.O. subtitulada',
        'Original, Spanish subs',
      ),
      VersionAudio.unknown => _t(
        context,
        'Idioma no indicado',
        'Language not stated',
      ),
    };

String versionBadgeLabel(BuildContext context, VersionBadge badge) =>
    switch (badge) {
      VersionBadge.recommended => _t(context, 'Recomendada', 'Recommended'),
      VersionBadge.best => _t(context, 'Mejor calidad', 'Best quality'),
      VersionBadge.compatible => _t(
        context,
        'Más compatible',
        'Most compatible',
      ),
      VersionBadge.lightest => _t(context, 'Más ligera', 'Lightest'),
    };

String formatVersionSize(int bytes) {
  const gb = 1 << 30;
  if (bytes >= gb) {
    final value = bytes / gb;
    return '${value.toStringAsFixed(value >= 100 ? 0 : 1).replaceAll('.', ',')} GB';
  }
  return '${(bytes / (1 << 20)).round()} MB';
}

/// One line summary for a details screen: "1080p · Dual · 5.1 · 8,2 GB".
String versionSummary(BuildContext context, VersionInfo info) {
  return [
    info.resolution ?? _t(context, 'Calidad desconocida', 'Unknown quality'),
    if (info.dolbyVision) 'Dolby Vision' else if (info.hdr != null) info.hdr!,
    if (info.audio != VersionAudio.unknown)
      switch (info.audio) {
        VersionAudio.dual => 'Dual',
        VersionAudio.vose => 'VOSE',
        VersionAudio.latino => _t(context, 'Latino', 'Latin'),
        VersionAudio.multi => 'Multi',
        _ => 'Castellano',
      },
    if (info.atmos) 'Atmos' else if (info.channels != null) info.channels!,
    if (info.sizeBytes != null) formatVersionSize(info.sizeBytes!),
  ].join(' · ');
}

/// Opens the selector. Returns the chosen version, or null when dismissed.
/// [onRemove] and [onInfo] add per-card actions (episodes keep their old
/// delete and technical details buttons).
Future<LocalLibraryItem?> showVersionPicker(
  BuildContext context, {
  required List<LocalLibraryItem> versions,
  LocalLibraryItem? selected,
  String? title,
  void Function(LocalLibraryItem item)? onRemove,
  void Function(LocalLibraryItem item)? onInfo,
}) {
  return showModalBottomSheet<LocalLibraryItem>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: MareaColors.surface,
    builder: (sheetContext) => VersionPickerSheet(
      versions: versions,
      selected: selected,
      title: title,
      onRemove: onRemove,
      onInfo: onInfo,
    ),
  );
}

class VersionPickerSheet extends StatelessWidget {
  const VersionPickerSheet({
    super.key,
    required this.versions,
    this.selected,
    this.title,
    this.onRemove,
    this.onInfo,
    this.maxRank,
  });

  final List<LocalLibraryItem> versions;
  final LocalLibraryItem? selected;
  final String? title;
  final void Function(LocalLibraryItem item)? onRemove;
  final void Function(LocalLibraryItem item)? onInfo;

  /// Overrides [deviceMaxRank] (tests).
  final int? maxRank;

  @override
  Widget build(BuildContext context) {
    // Identical release names are the same version: one card, the rest as
    // "N copias más" (never merged for deletion).
    final groups = <String, List<LocalLibraryItem>>{};
    for (final item in versions) {
      groups.putIfAbsent(item.releaseName, () => []).add(item);
    }
    final heads = [for (final g in groups.values) g.first];
    final infos = [
      for (final item in heads) VersionInfo.parse(item.releaseName),
    ];
    final badges = versionBadges(infos, maxRank: maxRank ?? deviceMaxRank());
    // Recommended first, then by quality.
    final order = List.generate(heads.length, (i) => i)
      ..sort((a, b) {
        final ra = badges[a].contains(VersionBadge.recommended) ? 1 : 0;
        final rb = badges[b].contains(VersionBadge.recommended) ? 1 : 0;
        if (ra != rb) return rb - ra;
        return infos[b].qualityScore - infos[a].qualityScore;
      });
    final height = MediaQuery.sizeOf(context).height;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height * 0.85),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
              child: Text(
                title ?? _t(context, 'Elegir versión', 'Choose version'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: MareaColors.foam,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                _t(
                  context,
                  '${versions.length} ${versions.length == 1 ? 'versión' : 'versiones'} · datos leídos del nombre',
                  '${versions.length} ${versions.length == 1 ? 'version' : 'versions'} · read from the release name',
                ),
                style: const TextStyle(fontSize: 12, color: Color(0xFF8C97A3)),
              ),
            ),
            for (final i in order) ...[
              VersionCard(
                item: heads[i],
                info: infos[i],
                badges: badges[i],
                selected: groups[heads[i].releaseName]!.any(
                  (c) => c.nzbPath == selected?.nzbPath,
                ),
                onTap: () => Navigator.pop(context, heads[i]),
                onRemove: onRemove == null || !heads[i].imported
                    ? null
                    : () {
                        Navigator.pop(context);
                        onRemove!(heads[i]);
                      },
                onInfo: onInfo == null ? null : () => onInfo!(heads[i]),
              ),
              if (groups[heads[i].releaseName]!.length > 1)
                Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                    title: Text(
                      _t(
                        context,
                        '${groups[heads[i].releaseName]!.length - 1} copias más de esta versión',
                        '${groups[heads[i].releaseName]!.length - 1} more copies of this version',
                      ),
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      _t(context, 'Útiles si una falla', 'Useful if one fails'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF8C97A3),
                      ),
                    ),
                    children: [
                      for (final copy in groups[heads[i].releaseName]!.skip(1))
                        ListTile(
                          dense: true,
                          leading: Icon(
                            copy.nzbPath == selected?.nzbPath
                                ? Icons.check_circle_rounded
                                : Icons.copy_rounded,
                            color: copy.nzbPath == selected?.nzbPath
                                ? MareaColors.lagoon
                                : null,
                          ),
                          title: Text(
                            _t(
                              context,
                              'Copia alternativa',
                              'Alternative copy',
                            ),
                          ),
                          onTap: () => Navigator.pop(context, copy),
                          trailing: onRemove == null || !copy.imported
                              ? null
                              : IconButton(
                                  tooltip: _t(
                                    context,
                                    'Eliminar esta copia',
                                    'Delete this copy',
                                  ),
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () {
                                    Navigator.pop(context);
                                    onRemove!(copy);
                                  },
                                ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class VersionCard extends StatelessWidget {
  const VersionCard({
    super.key,
    required this.item,
    required this.info,
    required this.badges,
    required this.selected,
    required this.onTap,
    this.onRemove,
    this.onInfo,
  });

  final LocalLibraryItem item;
  final VersionInfo info;
  final Set<VersionBadge> badges;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  final VoidCallback? onInfo;

  @override
  Widget build(BuildContext context) {
    final recommended = badges.contains(VersionBadge.recommended);
    final chips = <String>[
      if (info.dolbyVision) 'Dolby Vision',
      if (info.hdr != null) info.hdr!,
      if (info.atmos) 'Atmos',
      if (info.channels != null) info.channels!,
      if (info.codec != null) info.codec!,
      if (info.source != null) info.source!,
    ];
    final details = [
      versionAudioLabel(context, info.audio),
      CloudLibrary.isCloudPath(item.nzbPath) ? 'Cloud' : 'Local',
      if (info.audioFormat != null) info.audioFormat!,
      if (info.sizeBytes != null) formatVersionSize(info.sizeBytes!),
    ].join(' · ');
    final border = selected || recommended
        ? MareaColors.coral
        : MareaColors.line;
    return Semantics(
      button: true,
      selected: selected,
      label: [
        info.resolution ??
            _t(context, 'Calidad desconocida', 'Unknown quality'),
        for (final b in badges) versionBadgeLabel(context, b),
        ...chips,
        details,
      ].join(', '),
      excludeSemantics: true,
      child: Material(
        color: selected || recommended
            ? MareaColors.surface2
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MareaShapes.radius),
          side: BorderSide(
            color: border,
            width: selected || recommended ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            info.resolution ??
                                _t(context, 'Resolución no indicada', 'Resolution not stated'),
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: MareaColors.foam,
                              letterSpacing: -0.3,
                            ),
                          ),
                          for (final badge in badges) _BadgePill(badge: badge),
                        ],
                      ),
                      if (chips.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [for (final chip in chips) _Chip(chip)],
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        details,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFFA9B4BF),
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.play_circle_outline_rounded,
                        color: selected ? MareaColors.lagoon : Colors.white54,
                      ),
                    ),
                    if (onInfo != null)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: _t(
                          context,
                          'Información técnica',
                          'Technical details',
                        ),
                        icon: const Icon(Icons.info_outline, size: 20),
                        onPressed: onInfo,
                      ),
                    if (onRemove != null)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: _t(
                          context,
                          'Eliminar esta copia',
                          'Delete this copy',
                        ),
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: onRemove,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.badge});
  final VersionBadge badge;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, Color? line) = switch (badge) {
      VersionBadge.recommended => (
        MareaColors.coral,
        const Color(0xFF24100A),
        null,
      ),
      VersionBadge.best => (MareaColors.lagoon, const Color(0xFF04211F), null),
      _ => (Colors.transparent, const Color(0xFFC9D2DA), Colors.white38),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: line == null ? null : Border.all(color: line),
      ),
      child: Text(
        versionBadgeLabel(context, badge),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Colors.white24),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 11, color: MareaColors.foam),
    ),
  );
}
