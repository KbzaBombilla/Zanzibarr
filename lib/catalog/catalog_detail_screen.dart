import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../search/search_screen.dart';
import '../settings/ui_preferences.dart';
import 'castilian_trailer.dart';
import 'catalog_service.dart';
import 'catalog_widgets.dart';
import 'library_store.dart';
import 'trailer_screen.dart';

/// Katalog ayrıntısı: fon görseli, büyük afiş, tam metadata, kadro ve
/// fragman oynatma + takip + indexer araması.
class CatalogDetailScreen extends StatefulWidget {
  const CatalogDetailScreen({
    super.key,
    required this.title,
    required this.service,
    required this.libraryStore,
    this.uiPreferences,
  });

  final CatalogTitle title;
  final CatalogService service;
  final LibraryStore libraryStore;
  final UiPreferencesController? uiPreferences;

  @override
  State<CatalogDetailScreen> createState() => _CatalogDetailScreenState();
}

class _CatalogDetailScreenState extends State<CatalogDetailScreen> {
  CatalogTitle? _detail;
  bool _loading = true;
  bool _tracked = false;
  bool _movieWatched = false;
  Set<String> _watchedEpisodes = const {};
  final Map<int, List<CatalogEpisode>> _episodes = {};
  final Set<int> _loadingSeasons = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  CatalogTitle get _title => _detail ?? widget.title;

  String get _language => Localizations.localeOf(context).toLanguageTag();

  Future<void> _load() async {
    final entries = await widget.libraryStore.load();
    // Liste beklerken ekran kapanmış olabilir; _language context okur.
    if (!mounted) return;
    LibraryEntry? entry;
    for (final item in entries) {
      if (item.key == _title.key) {
        entry = item;
        break;
      }
    }
    final detail = widget.title.isMovie
        ? await widget.service.movieDetails(_title.tmdbId, language: _language)
        : await widget.service.tvDetails(_title.tmdbId, language: _language);
    if (!mounted) return;
    setState(() {
      _detail = detail ?? widget.title;
      _loading = false;
      _tracked = entry != null;
      _movieWatched = entry?.movieWatched ?? false;
      _watchedEpisodes = {...?entry?.watchedEpisodes};
    });
  }

  Future<void> _toggleTrack() async {
    if (_tracked) {
      await widget.libraryStore.remove(_title.key);
    } else {
      await widget.libraryStore.upsert(LibraryEntry.fromTitle(_title));
    }
    if (!mounted) return;
    setState(() {
      // Kayıt silindiğinde işaretler de gider: yeniden eklenen dizi temiz
      // başlar, ekranda eski "izlendi" durumu kalmaz.
      if (_tracked) {
        _movieWatched = false;
        _watchedEpisodes = const {};
      }
      _tracked = !_tracked;
    });
  }

  Future<void> _toggleMovieWatched() async {
    final next = !_movieWatched;
    await widget.libraryStore.setMovieWatched(_title.key, watched: next);
    if (!mounted) return;
    setState(() => _movieWatched = next);
  }

  Future<void> _toggleEpisode(int season, int episode) async {
    final code = episodeCode(season, episode);
    final watched = !_watchedEpisodes.contains(code);
    // Takip edilmeyen diziye işaret yazılamaz (setEpisodeWatched sessizce
    // dönerdi); işaretlemek kaydı da başlatır.
    if (!_tracked) {
      await widget.libraryStore.upsert(LibraryEntry.fromTitle(_title));
    }
    await widget.libraryStore.setEpisodeWatched(
      _title.key,
      season,
      episode,
      watched: watched,
    );
    if (!mounted) return;
    setState(() {
      _tracked = true;
      final next = {..._watchedEpisodes};
      if (watched) {
        next.add(code);
      } else {
        next.remove(code);
      }
      _watchedEpisodes = next;
    });
  }

  Future<void> _loadSeason(int season) async {
    if (_episodes.containsKey(season) || _loadingSeasons.contains(season)) {
      return;
    }
    setState(() => _loadingSeasons.add(season));
    List<CatalogEpisode>? episodes;
    try {
      episodes = await widget.service.seasonEpisodes(
        _title.tmdbId,
        season,
        language: _language,
      );
    } catch (_) {
      // Hata bölümü önbelleğe yazılmaz: sezon yeniden açılınca tekrar denenir.
    }
    if (!mounted) return;
    setState(() {
      if (episodes != null) _episodes[season] = episodes;
      _loadingSeasons.remove(season);
    });
  }

  void _searchIndexer(String query) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchScreen(
          uiPreferences: widget.uiPreferences,
          initialQuery: query,
        ),
      ),
    );
  }

  void _openTrailer(CatalogVideo video) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            TrailerScreen(video: video, title: _title.originalTitle),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final title = _title;
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverAppBar(
                  pinned: true,
                  expandedHeight: 300,
                  backgroundColor: theme.scaffoldBackgroundColor,
                  title: Text(
                    title.title,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  flexibleSpace: FlexibleSpaceBar(
                    background: Stack(
                      fit: StackFit.expand,
                      children: [
                        CatalogPoster(
                          path: title.backdropUrl(),
                          icon: title.isMovie
                              ? Icons.movie_rounded
                              : Icons.live_tv_rounded,
                          iconSize: 56,
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                theme.scaffoldBackgroundColor.withValues(
                                  alpha: 0.15,
                                ),
                                theme.scaffoldBackgroundColor.withValues(
                                  alpha: 0.85,
                                ),
                                theme.scaffoldBackgroundColor,
                              ],
                              stops: const [0, 0.62, 1],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _header(theme, l10n, title),
                        const SizedBox(height: 20),
                        _actions(l10n, title),
                        if (_tracked && title.isMovie) ...[
                          const SizedBox(height: 4),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _movieWatched,
                            onChanged: (_) => _toggleMovieWatched(),
                            title: Text(
                              _movieWatched
                                  ? l10n.catalogWatchedLabel
                                  : l10n.catalogUnwatchedLabel,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                        ],
                        if (title.overview != null &&
                            title.overview!.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          _Section(
                            title: l10n.metadataOverviewTitle,
                            child: Text(
                              title.overview!,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                        if (title.director != null) ...[
                          const SizedBox(height: 20),
                          _Section(
                            title: l10n.metadataDirectorLabel,
                            child: Text(
                              title.director!,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                        ],
                        if (title.castMembers.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          _Section(
                            title: l10n.catalogCastTitle,
                            child: _CastRow(members: title.castMembers),
                          ),
                        ],
                        if (!title.isMovie && title.seasons.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          _Section(
                            title: l10n.catalogSeasonsTitle,
                            child: Column(
                              children: [
                                for (final season in title.seasons)
                                  _SeasonSection(
                                    season: season,
                                    episodes: _episodes[season.seasonNumber],
                                    loading: _loadingSeasons.contains(
                                      season.seasonNumber,
                                    ),
                                    watched: _watchedEpisodes,
                                    onExpand: () =>
                                        _loadSeason(season.seasonNumber),
                                    onSearch: (episode) => _searchIndexer(
                                      episodeIndexerQuery(
                                        title,
                                        episode.seasonNumber,
                                        episode.episodeNumber,
                                      ),
                                    ),
                                    onToggleWatched: (episode) => _toggleEpisode(
                                      episode.seasonNumber,
                                      episode.episodeNumber,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  /// Büyük afiş + başlık + künye satırı.
  Widget _header(ThemeData theme, AppLocalizations l10n, CatalogTitle title) {
    final meta = <String>[
      if (title.year != null) '${title.year}',
      if (title.runtimeMinutes != null)
        '${title.runtimeMinutes} ${l10n.metadataMinutesShort}',
      if (title.status != null && title.status!.isNotEmpty) title.status!,
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: 150,
            height: 225,
            child: CatalogPoster(
              path: title.posterUrl(width: 500),
              icon: title.isMovie ? Icons.movie_rounded : Icons.live_tv_rounded,
              iconSize: 40,
            ),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              if (title.originalTitle != title.title) ...[
                const SizedBox(height: 6),
                Text(
                  title.originalTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  meta.join(' · '),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (title.rating != null && title.rating! > 0) ...[
                const SizedBox(height: 12),
                _RatingBadge(rating: title.rating!, votes: title.votes),
              ],
              if (title.genres.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final genre in title.genres)
                      Chip(
                        label: Text(genre),
                        labelStyle: theme.textTheme.labelMedium,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Fragman / indexer / takip düğmeleri.
  Widget _actions(AppLocalizations l10n, CatalogTitle title) {
    // Spanish UI: castellano trailers only, none rather than another dub.
    final spanish = _language.toLowerCase().startsWith('es');
    final trailer = spanish ? null : title.trailer;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        if (spanish)
          CastilianTrailerButton(mediaType: title.isMovie ? 'movie' : 'tv',
              tmdbId: title.tmdbId, title: title.originalTitle),
        if (trailer != null)
          FilledButton.icon(
            onPressed: () => _openTrailer(trailer),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(l10n.catalogTrailerLabel),
          ),
        FilledButton.tonalIcon(
          onPressed: () => _searchIndexer(
            title.isMovie ? movieIndexerQuery(title) : title.originalTitle,
          ),
          icon: const Icon(Icons.travel_explore_rounded),
          label: Text(l10n.catalogSearchIndexerTooltip),
        ),
        OutlinedButton.icon(
          onPressed: _toggleTrack,
          icon: Icon(
            _tracked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
          ),
          label: Text(
            _tracked ? l10n.catalogUntrackLabel : l10n.catalogTrackLabel,
          ),
        ),
      ],
    );
  }
}

/// Başlıklı bölüm (Özet, Yönetmen, Oyuncular, Sezonlar).
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        child,
      ],
    );
  }
}

/// Puan + oy sayısı rozeti.
class _RatingBadge extends StatelessWidget {
  const _RatingBadge({required this.rating, this.votes});

  final double rating;
  final int? votes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, size: 18, color: Colors.amber),
          const SizedBox(width: 4),
          Text(
            rating.toStringAsFixed(1),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (votes != null && votes! > 0) ...[
            const SizedBox(width: 6),
            Text(
              '(${votes!})',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Yatay kaydırılan kadro şeridi: profil fotoğrafı, ad, rol.
class _CastRow extends StatelessWidget {
  const _CastRow({required this.members});

  final List<CatalogCastMember> members;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 176,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: members.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          final member = members[index];
          return SizedBox(
            width: 104,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ClipOval(
                  child: SizedBox(
                    width: 88,
                    height: 88,
                    child: CatalogPoster(
                      path: member.profileUrl(width: 185),
                      icon: Icons.person_rounded,
                      iconSize: 36,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  member.name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (member.character.isNotEmpty)
                  Text(
                    member.character,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Sezon başlığı + genişletilince yüklenen bölüm listesi.
class _SeasonSection extends StatelessWidget {
  const _SeasonSection({
    required this.season,
    required this.episodes,
    required this.loading,
    required this.watched,
    required this.onExpand,
    required this.onSearch,
    required this.onToggleWatched,
  });

  final CatalogSeason season;
  final List<CatalogEpisode>? episodes;
  final bool loading;
  final Set<String> watched;
  final VoidCallback onExpand;
  final void Function(CatalogEpisode) onSearch;
  final void Function(CatalogEpisode) onToggleWatched;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      onExpansionChanged: (expanded) {
        if (expanded) onExpand();
      },
      leading: season.posterPath == null
          ? null
          : ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 36,
                height: 54,
                child: CatalogPoster(
                  path: 'https://image.tmdb.org/t/p/w185${season.posterPath}',
                  icon: Icons.live_tv_rounded,
                  iconSize: 18,
                ),
              ),
            ),
      title: Text(
        season.name.isEmpty
            ? '${l10n.catalogSeasonsTitle} ${season.seasonNumber}'
            : season.name,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: season.episodeCount > 0
          ? Text(
              l10n.catalogEpisodesCount(season.episodeCount),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          : null,
      children: [
        if (loading)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (episodes == null)
          const SizedBox.shrink()
        else if (episodes!.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(l10n.catalogEmpty),
          )
        else
          for (final episode in episodes!)
            _EpisodeTile(
              episode: episode,
              watched: watched.contains(episode.code),
              onToggleWatched: () => onToggleWatched(episode),
              onSearch: () => onSearch(episode),
            ),
      ],
    );
  }
}

/// Tek bölüm satırı: küçük görsel, kod + ad, izlendi anahtarı, arama.
class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile({
    required this.episode,
    required this.watched,
    required this.onToggleWatched,
    required this.onSearch,
  });

  final CatalogEpisode episode;
  final bool watched;
  final VoidCallback onToggleWatched;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 96,
              height: 54,
              child: CatalogPoster(
                path: episode.stillPath == null
                    ? null
                    : 'https://image.tmdb.org/t/p/w185${episode.stillPath}',
                icon: Icons.movie_rounded,
                iconSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${episode.code}${episode.name.isEmpty ? '' : ' · ${episode.name}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (episode.airDate != null)
                  Text(
                    episode.airDate!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: watched
                ? l10n.catalogWatchedLabel
                : l10n.catalogUnwatchedLabel,
            icon: Icon(
              watched
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: watched ? theme.colorScheme.primary : null,
            ),
            onPressed: onToggleWatched,
          ),
          IconButton(
            tooltip: l10n.catalogSearchIndexerTooltip,
            icon: const Icon(Icons.travel_explore_rounded),
            onPressed: onSearch,
          ),
        ],
      ),
    );
  }
}
