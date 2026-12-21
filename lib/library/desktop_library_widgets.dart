import 'dart:async';

import 'package:flutter/material.dart';

import '../catalog/catalog_widgets.dart';
import '../metadata/metadata_service.dart';
import '../theme/marea_theme.dart';
import 'local_library.dart';
import 'version_info.dart';
import 'version_picker.dart';

String _label(BuildContext context, String es, String en) =>
    Localizations.localeOf(context).languageCode == 'es' ? es : en;

class DesktopNavItem extends StatelessWidget {
  const DesktopNavItem({super.key, required this.icon, required this.label,
    required this.onTap, required this.compact, this.active = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool compact;
  final bool active;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: compact
      ? IconButton(
          tooltip: label, onPressed: onTap, isSelected: active,
          icon: Icon(icon), selectedIcon: Icon(icon, color: MareaColors.coral),
        )
      : ListTile(
          dense: true,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          leading: Icon(icon), title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          selected: active, selectedColor: MareaColors.coral,
          selectedTileColor: MareaColors.lagoon.withValues(alpha: .13),
          onTap: onTap,
        ),
  );
}

/// Cinematic hero backed by the actual metadata of a locally available title.
/// The artwork is optional so offline titles remain usable.
class DesktopHero extends StatelessWidget {
  const DesktopHero({super.key, required this.metadata, required this.title,
    required this.year, required this.favorite, required this.onPlay,
    required this.onDetails, required this.onFavorite});
  final Future<MediaMetadata?> metadata;
  final String title;
  final int? year;
  final bool favorite;
  final Future<void> Function() onPlay;
  final VoidCallback onDetails;
  final Future<bool> Function() onFavorite;

  @override
  Widget build(BuildContext context) => FutureBuilder<MediaMetadata?>(
    future: metadata,
    builder: (context, snapshot) {
      final info = snapshot.data;
      final name = info?.title ?? title;
      final releaseYear = info?.year ?? year;
      final runtime = info?.runtimeMinutes;
      final facts = [if (releaseYear != null) '$releaseYear',
        if (runtime != null) '$runtime min',
        if (info != null) ...info.genres.take(2)];
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(children: [
          Positioned.fill(child: ColoredBox(color: MareaColors.abyss,
            child: Align(alignment: Alignment.centerRight,
              child: FractionallySizedBox(widthFactor: .72, heightFactor: 1,
                child: CatalogPoster(path: info?.backdropUrl(width: 1280) ?? info?.posterUrl(width: 500),
                  icon: Icons.movie_outlined))))),
          const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF0B1117), Color(0xEE0B1117),
              Color(0x220B1117)], stops: [0, .35, 1]),
          ))),
          Padding(padding: const EdgeInsets.all(28), child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480, minHeight: 224),
            child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(name, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.w800, color: MareaColors.foam)),
                if (facts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(facts.join(' · '), style: const TextStyle(color: Colors.white70)),
                ],
                if (info?.overview?.trim().isNotEmpty ?? false) ...[
                  const SizedBox(height: 12),
                  Text(info!.overview!, maxLines: 3, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70)),
                ],
                const SizedBox(height: 18),
                Wrap(spacing: 10, runSpacing: 8, children: [
                  FilledButton.icon(onPressed: () => unawaited(onPlay()),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(_label(context, 'Reproducir', 'Play'))),
                  OutlinedButton.icon(onPressed: () => unawaited(onFavorite()),
                    icon: Icon(favorite ? Icons.check : Icons.add, color: Colors.white),
                    label: Text(_label(context, favorite ? 'En mi lista' : 'Mi lista',
                      favorite ? 'In my list' : 'My list'), style: const TextStyle(color: Colors.white))),
                  IconButton(onPressed: onDetails, tooltip: _label(context, 'Detalles', 'Details'),
                    icon: const Icon(Icons.info_outline, color: Colors.white)),
                ]),
              ],
            ),
          )),
        ]),
      );
    },
  );
}

class DesktopMoviePanel extends StatefulWidget {
  const DesktopMoviePanel({super.key, required this.item, required this.versions,
    required this.metadata, required this.favorite, required this.onFavorite,
    required this.onPlay, required this.onDetails, required this.onClose});
  final LocalLibraryItem item;
  final List<LocalLibraryItem> versions;
  final Future<MediaMetadata?> metadata;
  final bool favorite;
  final Future<bool> Function() onFavorite;
  final Future<void> Function(LocalLibraryItem) onPlay;
  final VoidCallback onDetails;
  final VoidCallback onClose;

  @override
  State<DesktopMoviePanel> createState() => _DesktopMoviePanelState();
}

class _DesktopMoviePanelState extends State<DesktopMoviePanel> {
  String? _selectedPath;
  bool _favoriting = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final versions = visibleQualityVersions(widget.versions);
    if (versions.isEmpty) return const SizedBox.shrink();
    final badges = versionBadges(versions.map(versionInfoFor).toList(), maxRank: deviceMaxRank());
    final recommended = badges.indexWhere((b) => b.contains(VersionBadge.recommended));
    final selected = versions.where((item) => item.nzbPath == _selectedPath).firstOrNull ??
        versions[recommended < 0 ? 0 : recommended];
    return ColoredBox(color: theme.colorScheme.surface,
      child: FutureBuilder<MediaMetadata?>(
        future: widget.metadata,
        builder: (context, snapshot) {
          final info = snapshot.data;
          final title = info?.title ?? widget.item.title;
          final year = info?.year ?? widget.item.year;
          final runtime = info?.runtimeMinutes;
          final rating = info?.tmdbRating;
          final facts = [if (year != null) '$year',
            if (runtime != null) '$runtime min',
            if (rating != null) 'TMDB ${rating.toStringAsFixed(1)}'];
          return ListView(padding: const EdgeInsets.all(16), children: [
            Align(alignment: Alignment.centerRight,
              child: IconButton(tooltip: _label(context, 'Cerrar ficha', 'Close details'),
                onPressed: widget.onClose, icon: const Icon(Icons.close))),
            AspectRatio(aspectRatio: 16 / 9,
              child: ClipRRect(borderRadius: BorderRadius.circular(12),
                child: CatalogPoster(path: info?.backdropUrl() ?? info?.posterUrl(width: 342),
                  icon: Icons.movie_outlined, title: title, year: info?.year ?? widget.item.year))),
            const SizedBox(height: 16),
            Text(title, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            if (facts.isNotEmpty) Text(facts.join(' · ')),
            if (info?.overview?.trim().isNotEmpty ?? false) ...[
              const SizedBox(height: 16), Text(info!.overview!),
            ],
            const SizedBox(height: 18),
            Text(_label(context, 'Calidad disponible', 'Available quality'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final item in versions)
                ChoiceChip(label: Text(versionInfoFor(item).qualityLabel ??
                    _label(context, 'Sin identificar', 'Unknown')),
                  selected: item.nzbPath == selected.nzbPath,
                  onSelected: (_) => setState(() => _selectedPath = item.nzbPath)),
            ]),
            const SizedBox(height: 18),
            FilledButton.icon(key: const ValueKey('desktop-play'),
              onPressed: () => unawaited(widget.onPlay(selected)),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(_label(context, 'Reproducir', 'Play'))),
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: _favoriting ? null : () async {
              setState(() => _favoriting = true);
              try { await widget.onFavorite(); }
              finally { if (mounted) setState(() => _favoriting = false); }
            }, icon: Icon(widget.favorite ? Icons.check : Icons.add),
              label: Text(_label(context, widget.favorite ? 'En mi lista' : 'Mi lista',
                widget.favorite ? 'In my list' : 'My list'))),
            TextButton(onPressed: widget.onDetails,
              child: Text(_label(context, 'Ficha completa', 'Full details'))),
          ]);
        },
      ),
    );
  }
}
