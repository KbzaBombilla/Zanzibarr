import 'package:flutter/material.dart';

import '../settings/http_user_agent.dart';

import '../l10n/app_localizations.dart';
import 'metadata_service.dart';

/// Arama kartının rozet satırına eklenen metadata rozetleri: puan, tür ve
/// süre. Metadata yoksa boş liste döner (kart hiç değişmez).
///
/// Rozetler kartın kendi rozetleriyle aynı görsel dili taşır (10pt, yuvarlak
/// 6px, düşük alfalı dolgu) — ayrı bir bileşen gibi görünmesin.
List<Widget> metadataChips(BuildContext context, MediaMetadata metadata) {
  final l10n = AppLocalizations.of(context);
  final imdb = metadata.imdbRating;
  final tmdb = metadata.tmdbRating;
  final rating = imdb ?? tmdb;
  final ratingLabel = imdb != null ? 'IMDb' : (tmdb != null ? 'TMDB' : null);
  final runtime = metadata.runtimeMinutes;
  return [
    if (rating != null && ratingLabel != null)
      _chip(
        context,
        icon: Icons.star_rounded,
        label: '${rating.toStringAsFixed(1)} $ratingLabel',
        color: const Color(0xFFE0A800),
      ),
    for (final genre in metadata.genres.take(2)) _chip(context, label: genre),
    if (runtime != null)
      _chip(
        context,
        icon: Icons.schedule_rounded,
        label: '$runtime ${l10n.metadataMinutesShort}',
      ),
  ];
}

Widget _chip(
  BuildContext context, {
  required String label,
  IconData? icon,
  Color? color,
}) {
  final foreground = Theme.of(context).colorScheme.onSurface;
  final tone = color ?? foreground.withValues(alpha: 0.75);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: (color ?? foreground).withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: tone),
          const SizedBox(width: 3),
        ],
        Text(
          label,
          style: TextStyle(
            color: tone,
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ],
    ),
  );
}

/// Arama kartındaki küçük afiş. Yükleme/ağ hatasında kartın tür simgesine
/// düşer; bu yüzden kart tarafında ek bir yer tutucu gerekmez.
class MetadataPoster extends StatelessWidget {
  const MetadataPoster({
    super.key,
    required this.url,
    this.width = 38,
    this.height = 38,
    this.fallbackIcon = Icons.movie_outlined,
  });

  final String url;
  final double width;
  final double height;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final foreground = Theme.of(context).colorScheme.onSurface;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        url,
        headers: httpUserAgentHeaders,
        width: width,
        height: height,
        fit: BoxFit.cover,
        // Afiş çözünürlüğü düşük (TMDB w92); pürüzsüz küçültme yeterli.
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) => Icon(
          fallbackIcon,
          size: 19,
          color: foreground.withValues(alpha: 0.7),
        ),
      ),
    );
  }
}

/// Metadata ayrıntı sayfasını (afiş, puanlar, tür, yönetmen, oyuncular,
/// özet) alt sayfa olarak açar. Veri zaten elde olduğu için burada ağ
/// isteği yoktur.
Future<void> showMetadataDetails(
  BuildContext context, {
  required MediaMetadata metadata,
  required String releaseTitle,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) =>
        _MetadataSheet(metadata: metadata, releaseTitle: releaseTitle),
  );
}

class _MetadataSheet extends StatelessWidget {
  const _MetadataSheet({required this.metadata, required this.releaseTitle});

  final MediaMetadata metadata;
  final String releaseTitle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final poster = metadata.posterUrl(width: 185);
    final title = metadata.title ?? releaseTitle;
    final facts = <String>[
      if (metadata.year != null) '${metadata.year}',
      if (metadata.runtimeMinutes != null)
        '${metadata.runtimeMinutes} ${l10n.metadataMinutesShort}',
      ...metadata.genres.take(3),
    ];
    final imdb = metadata.imdbRating;
    final tmdb = metadata.tmdbRating;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (poster != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      poster,
                      headers: httpUserAgentHeaders,
                      width: 92,
                      height: 138,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (facts.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          facts.join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: foreground.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (imdb != null)
                            _chip(
                              context,
                              icon: Icons.star_rounded,
                              label:
                                  '${imdb.toStringAsFixed(1)} IMDb'
                                  '${metadata.imdbVotes != null ? ' · ${_compact(metadata.imdbVotes!)}' : ''}',
                              color: const Color(0xFFE0A800),
                            ),
                          if (tmdb != null)
                            _chip(
                              context,
                              icon: Icons.star_border_rounded,
                              label: '${tmdb.toStringAsFixed(1)} TMDB',
                            ),
                          if (metadata.metascore != null)
                            _chip(
                              context,
                              label: 'Metascore ${metadata.metascore}',
                              color: const Color(0xFF4C9A2A),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (metadata.overview != null) ...[
              const SizedBox(height: 18),
              _sectionLabel(context, l10n.metadataOverviewTitle),
              const SizedBox(height: 4),
              Text(
                metadata.overview!,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
              ),
            ],
            if (metadata.director != null) ...[
              const SizedBox(height: 14),
              _sectionLabel(context, l10n.metadataDirectorLabel),
              const SizedBox(height: 2),
              Text(metadata.director!, style: theme.textTheme.bodyMedium),
            ],
            if (metadata.cast.isNotEmpty) ...[
              const SizedBox(height: 14),
              _sectionLabel(context, l10n.metadataCastLabel),
              const SizedBox(height: 2),
              Text(
                metadata.cast.join(', '),
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String text) {
    final foreground = Theme.of(context).colorScheme.onSurface;
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        color: foreground.withValues(alpha: 0.45),
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    );
  }

  /// 1.2M / 12.4K biçiminde oy sayısı.
  static String _compact(int value) {
    if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}K';
    return '$value';
  }
}
