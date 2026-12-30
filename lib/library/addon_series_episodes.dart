import 'dart:async';

import 'package:flutter/material.dart';

import '../accounts/account_service.dart';
import '../accounts/profile_sync.dart';
import '../catalog/catalog_service.dart';
import '../metadata/metadata_service.dart';
import '../player/playback_history.dart';
import '../theme/marea_glass.dart';
import '../theme/marea_tv.dart';
import 'addon_catalog_client.dart';
import 'addon_episode_watch.dart';

String _t(BuildContext context, String es, String en) =>
    Localizations.localeOf(context).languageCode == 'es' ? es : en;

/// Native-library-style episode shelf for a declared external series.
/// A series detail resolves episode metadata, never its entire stream list.
class AddonSeriesEpisodes extends StatefulWidget {
  const AddonSeriesEpisodes({
    super.key,
    required this.client,
    required this.uri,
    required this.manifest,
    required this.title,
    required this.playableBuilder,
    this.tmdbId,
    this.episodeCatalog,
    this.episodeMetadata,
    this.watchedStore,
  });

  final AddonCatalogClient client;
  final Uri uri;
  final AddonManifest manifest;
  final AddonTitle title;
  final Widget Function(AddonEpisode episode) playableBuilder;

  /// An exact TMDB identity already resolved for this title, never a title guess.
  final int? tmdbId;
  final CatalogService? episodeCatalog;
  final MetadataService? episodeMetadata;
  final WatchedEpisodeStore? watchedStore;

  @override
  State<AddonSeriesEpisodes> createState() => _AddonSeriesEpisodesState();
}

class _AddonSeriesEpisodesState extends State<AddonSeriesEpisodes> {
  AddonEpisodeWatchStore? _watch;
  CatalogService? _ownedCatalog;
  CatalogService get _catalog =>
      widget.episodeCatalog ?? (_ownedCatalog ??= CatalogService());
  MetadataService get _metadata =>
      widget.episodeMetadata ?? MetadataService.shared;
  final _firstEpisodeFocus = FocusNode(debugLabel: 'addon first episode');
  final _episodeInfo = <(int, int), CatalogEpisode>{};
  final _attemptedSeasons = <int>{};
  final _enrichingSeasons = <int>{};
  List<AddonEpisode> _episodes = const [];
  Set<String> _watched = const {};
  int? _selectedSeason;
  String? _selectedEpisode;
  String? _episodeError;
  bool _requested = false;
  bool _loading = true;
  bool _watchLoaded = false;
  bool _watchError = false;
  bool _watchBusy = false;
  int _watchGeneration = 0;
  int _profileGeneration = 0;
  Future<int?>? _tmdbLookup;

  @override
  void initState() {
    super.initState();
    WatchedEpisodeStore.changes.addListener(_watchedChanged);
    AccountService.changes.addListener(_profileChanged);
    unawaited(_bindWatch());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_requested) {
      _requested = true;
      unawaited(_loadEpisodes(Localizations.localeOf(context).toLanguageTag()));
    }
  }

  void _watchedChanged() => unawaited(_loadWatched());

  void _profileChanged() {
    if (!mounted) return;
    _profileGeneration++;
    _watchGeneration++;
    setState(() {
      _watch = null;
      _watched = const {};
      _watchLoaded = false;
      _watchError = false;
      _selectedEpisode = null;
    });
    unawaited(_bindWatch());
  }

  Future<void> _bindWatch() async {
    final profile = _profileGeneration;
    try {
      final store = widget.watchedStore ??
          WatchedEpisodeStore(storage: await ProfilePlaybackStorage.captureActive());
      if (!mounted || profile != _profileGeneration) return;
      _watch = AddonEpisodeWatchStore(manifestUri: widget.uri,
          manifest: widget.manifest, title: widget.title, store: store);
      await _loadWatched();
    } catch (_) {
      if (mounted && profile == _profileGeneration) {
        setState(() { _watchLoaded = false; _watchError = true; });
      }
    }
  }

  Future<void> _loadWatched() async {
    final watch = _watch;
    if (watch == null) return;
    final generation = ++_watchGeneration;
    try {
      final watched = await watch.load();
      if (!mounted || generation != _watchGeneration) return;
      setState(() {
        _watched = watched;
        _watchLoaded = true;
        _watchError = false;
      });
    } catch (_) {
      if (!mounted || generation != _watchGeneration) return;
      setState(() { _watchLoaded = false; _watchError = true; });
    }
  }

  Future<void> _loadEpisodes(String language) async {
    try {
      final declared = await widget.client.episodes(widget.uri, widget.manifest, widget.title);
      if (!mounted) return;
      final unique = <(int, int), AddonEpisode>{};
      for (final episode in declared) {
        unique.putIfAbsent((episode.season, episode.episode), () => episode);
      }
      final episodes = unique.values.toList()
        ..sort((a,b) => a.season != b.season
          ? a.season.compareTo(b.season) : a.episode.compareTo(b.episode));
      setState(() {
        _episodes = episodes;
        _selectedSeason = episodes.firstOrNull?.season;
      });
      _focusFirstEpisode();
      final season = _selectedSeason;
      if (season != null) unawaited(_enrichSeason(season, language));
    } on AddonCatalogException catch (error) {
      if (mounted) setState(() => _episodeError = error.message);
    } catch (_) {
      if (mounted) setState(() => _episodeError =
          _t(context, 'No se pudieron consultar los episodios del addon.',
              'Could not load addon episodes.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<int?> _exactTmdbId(String language) async {
    // All identities must agree if both an exact resolved ID and a declared
    // TMDB ID are available. Never search by a title or a season name.
    final declared = widget.title.identityTmdb;
    final resolved = widget.tmdbId;
    if (declared != null && resolved != null && declared != resolved) return null;
    final exact = declared ?? resolved;
    if (exact != null && exact > 0) return exact;
    final imdb = widget.title.identityImdb;
    if (imdb == null || !RegExp(r'^tt[0-9]+$').hasMatch(imdb)) return null;
    final data = await _metadata.lookupByImdbId(imdbId: imdb, mediaType: 'tv', language: language);
    if (data == null || (data.imdbId != null && data.imdbId != imdb)) return null;
    final id = int.tryParse(data.tmdbId ?? '');
    return id != null && id > 0 ? id : null;
  }

  Future<void> _enrichSeason(int season, String language) async {
    final episodes = _episodes.where((e) => e.season == season).toList();
    // Only request missing presentation metadata for a displayed/selected
    // season, and only once. The declared video IDs always remain authoritative.
    if (!episodes.any((e) => e.thumbnail == null || e.overview == null ||
        !e.titleAnnounced) || !_attemptedSeasons.add(season)) return;
    try {
      final settings = await MetadataSettingsStore().load();
      if (!mounted || !settings.isActive) return;
      setState(() => _enrichingSeasons.add(season));
      final id = await (_tmdbLookup ??= _exactTmdbId(language));
      if (!mounted || id == null) return;
      final official = await _catalog.seasonEpisodes(id, season, language: language);
      if (!mounted) return;
      final declaredNumbers = episodes.map((e) => e.episode).toSet();
      setState(() {
        for (final episode in official) {
          if (episode.seasonNumber == season && declaredNumbers.contains(episode.episodeNumber)) {
            _episodeInfo[(season, episode.episodeNumber)] = episode;
          }
        }
      });
    } catch (_) {
      // The title remains playable even when optional TMDB data is unavailable.
    } finally {
      if (mounted && _enrichingSeasons.contains(season)) {
        setState(() => _enrichingSeasons.remove(season));
      }
    }
  }

  void _focusFirstEpisode() {
    if (!MareaTv.enabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _firstEpisodeFocus.context != null &&
          ModalRoute.of(context)?.isCurrent == true) {
        _firstEpisodeFocus.requestFocus();
      }
    });
  }

  void _chooseSeason(int? season) {
    if (_selectedSeason == season) return;
    setState(() { _selectedSeason = season; _selectedEpisode = null; });
    _focusFirstEpisode();
    if (season != null) unawaited(_enrichSeason(season,
        Localizations.localeOf(context).toLanguageTag()));
  }

  void _chooseEpisode(AddonEpisode episode) {
    setState(() => _selectedEpisode =
        _selectedEpisode == episode.id ? null : episode.id);
    if (_selectedEpisode != null) unawaited(_enrichSeason(episode.season,
        Localizations.localeOf(context).toLanguageTag()));
  }

  bool _isWatched(AddonEpisode episode) => _watched.contains(_watch?.keyFor(episode));

  Future<void> _mark(List<AddonEpisode> episodes, bool watched,
      {bool entireSeries = false}) async {
    final watch = _watch;
    if (watch == null || !_watchLoaded || _watchBusy || episodes.isEmpty) return;
    final profile = _profileGeneration;
    if (entireSeries) {
      final confirmed = await showDialog<bool>(context: context, builder: (ctx) =>
        AlertDialog(
          title: Text(watched
              ? _t(ctx, 'Marcar toda la serie como vista', 'Mark entire series watched')
              : _t(ctx, 'Desmarcar toda la serie', 'Mark entire series unwatched')),
          content: Text(_t(ctx, 'Se aplicará solo a los episodios disponibles en esta fuente.',
              'This applies only to the episodes available from this source.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: Text(_t(ctx, 'Cancelar', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true),
                child: Text(_t(ctx, 'Confirmar', 'Confirm'))),
          ],
        ));
      if (confirmed != true || !mounted || _watchBusy ||
          profile != _profileGeneration) return;
    }
    setState(() => _watchBusy = true);
    try {
      await watch.setWatched(episodes, watched: watched);
      if (mounted && profile == _profileGeneration) await _loadWatched();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_t(context, 'No se pudo guardar el estado de visionado.',
            'Could not save watched status.'))));
    } finally {
      if (mounted) setState(() => _watchBusy = false);
    }
  }

  Uri? _officialThumbnail(CatalogEpisode? info) {
    final still = info?.stillPath;
    return still != null && RegExp(r'^/[A-Za-z0-9._-]+\.(?:jpg|jpeg|png|webp)$',
        caseSensitive: false).hasMatch(still)
        ? Uri.https('image.tmdb.org', '/t/p/w185$still') : null;
  }

  Widget _episodeRow(AddonEpisode episode, {required bool first}) {
    final theme = Theme.of(context);
    final info = _episodeInfo[(episode.season, episode.episode)];
    final watched = _isWatched(episode);
    final selected = _selectedEpisode == episode.id;
    final code = '${episode.season}x${episode.episode.toString().padLeft(2, '0')}';
    final thumbnail = episode.thumbnail ?? _officialThumbnail(info);
    final overview = episode.overview ?? info?.overview;
    final runtime = episode.runtimeMinutes ?? info?.runtimeMinutes;
    final airDate = episode.airDate ?? info?.airDate;
    final name = episode.titleAnnounced ? episode.title :
        (info?.name.isNotEmpty ?? false) ? info!.name : episode.title;
    Widget placeholder() => CircleAvatar(child: Text('${episode.episode}'));
    final tile = ListTile(
      key: ValueKey('addon-episode:${episode.season}:${episode.episode}'),
      focusNode: MareaTv.enabled && first ? _firstEpisodeFocus : null,
      selected: selected,
      selectedTileColor: theme.colorScheme.primary.withValues(alpha: .10),
      leading: thumbnail == null ? placeholder() : ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.network(thumbnail.toString(), width: 84, height: 48,
          fit: BoxFit.cover, errorBuilder: (_, _, _) => placeholder()),
      ),
      title: Text(name),
      subtitle: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text([code, if (runtime != null) '$runtime min',
            if (airDate != null) airDate,
            if (watched) _t(context, 'Visto', 'Watched')].join(' · ')),
          if (overview?.isNotEmpty ?? false)
            Text(overview!, maxLines: selected ? 4 : 2, overflow: TextOverflow.ellipsis),
        ]),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          key: ValueKey('addon-watched:${episode.season}:${episode.episode}'),
          tooltip: watched ? _t(context, 'Marcar como no visto', 'Mark unwatched') :
              _t(context, 'Marcar como visto', 'Mark watched'),
          icon: Icon(watched ? Icons.check_circle : Icons.check_circle_outline,
              color: watched ? theme.colorScheme.primary : null),
          onPressed: !_watchLoaded || _watchBusy ? null :
              () => unawaited(_mark([episode], !watched)),
        ),
        Icon(selected ? Icons.expand_less : Icons.expand_more),
      ]),
      onTap: () => _chooseEpisode(episode),
    );
    final Widget row = MareaTv.enabled ? Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: MareaFocusHalo(radius: 16, scale: 1.02, child: MareaGlass(
        borderRadius: BorderRadius.circular(16),
        child: Material(type: MaterialType.transparency, child: tile),
      )),
    ) : tile;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      row,
      if (selected) Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: widget.playableBuilder(episode),
      ),
    ]);
  }

  @override
  void dispose() {
    _watchGeneration++;
    WatchedEpisodeStore.changes.removeListener(_watchedChanged);
    AccountService.changes.removeListener(_profileChanged);
    _ownedCatalog?.dispose();
    _firstEpisodeFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const LinearProgressIndicator();
    if (_episodeError != null) return Text(_episodeError!);
    if (_episodes.isEmpty) return Text(_t(context,
        'El addon no proporciona una lista de episodios compatible.',
        'The addon does not provide a compatible episode list.'));
    final seasons = _episodes.map((e) => e.season).toSet().toList()..sort();
    final selectedEpisodes = _episodes.where((e) =>
        _selectedSeason == null || e.season == _selectedSeason).toList();
    final watchedCount = _episodes.where(_isWatched).length;
    final allWatched = watchedCount == _episodes.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: EdgeInsets.symmetric(horizontal: MareaTv.enabled ? 16 : 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_t(context, '${_episodes.length} capítulos', '${_episodes.length} episodes'),
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_watchLoaded) Text('$watchedCount/${_episodes.length} ${_t(context, "vistos", "watched")}'),
          if (_watchError) TextButton(onPressed: () => unawaited(_bindWatch()),
              child: Text(_t(context, 'Reintentar estado de visionado', 'Retry watched status'))),
          if (allWatched) ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.check_circle, color: theme.colorScheme.primary),
            title: Text(_t(context, 'Todos los capítulos disponibles vistos',
                'All available episodes watched')),
          ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: !_watchLoaded || _watchBusy ? null :
                  () => unawaited(_mark(_episodes, !allWatched, entireSeries: true)),
              icon: Icon(allWatched ? Icons.undo : Icons.done_all),
              label: Text(allWatched
                  ? _t(context, 'Desmarcar todos', 'Mark all unwatched')
                  : _t(context, 'Marcar todos como vistos', 'Mark all watched'))),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            // Prefer a season instead of laying out thousands of rows at once.
            // Smaller series may also show all declared episodes.
            if (_episodes.length <= 250)
              ChoiceChip(label: Text(_t(context, 'Todas', 'All')),
                selected: _selectedSeason == null,
                onSelected: (_) => _chooseSeason(null)),
            for (final season in seasons)
              ChoiceChip(label: Text(_t(context, 'Temporada $season', 'Season $season')),
                selected: _selectedSeason == season,
                onSelected: (_) => _chooseSeason(season)),
          ]),
          if (_enrichingSeasons.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 6),
              child: Text(_t(context, 'Cargando información de episodios…',
                  'Loading episode information…'), style: theme.textTheme.bodySmall)),
        ]),
      ),
      for (var index = 0; index < selectedEpisodes.length; index++) ...[
        if (index == 0 || selectedEpisodes[index - 1].season != selectedEpisodes[index].season)
          Padding(padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
            child: Text(_t(context, 'Temporada ${selectedEpisodes[index].season}',
                'Season ${selectedEpisodes[index].season}'),
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary, fontWeight: FontWeight.w700))),
        _episodeRow(selectedEpisodes[index], first: index == 0),
      ],
    ]);
  }
}
