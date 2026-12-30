import '../accounts/account_service.dart';
import '../theme/holiday_effects.dart';
import '../accounts/profile_sync.dart';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../catalog/catalog_widgets.dart';
import '../accounts/account_screen.dart';
import '../catalog/catalog_service.dart';
import '../player/library_episode_run.dart';
import '../player/display_title.dart';
import '../player/playback_tabs.dart';
import '../l10n/app_localizations.dart';
import '../metadata/metadata_service.dart';
import '../player/player_launcher.dart';
import '../player/playback_history.dart';
import '../remote/library_sync.dart';
import '../remote/send_to_tv.dart';
import '../theme/marea_glass.dart';
import '../theme/marea_theme.dart';
import '../theme/marea_tv.dart';
import '../tv_focus.dart';
import 'local_library.dart';
import 'library_watch_state.dart';
import 'cloud_library.dart';
import 'cloud_library_settings.dart';
import '../catalog/castilian_trailer.dart';
import 'version_info.dart';
import 'quality_pills.dart';
import 'version_picker.dart';
import 'saga_discovery_screen.dart';
import 'saga_discovery.dart';
import 'cinematic_home.dart';
import 'addon_library_preview.dart';
import 'addon_catalog_client.dart';
import 'addon_catalog_session.dart';
import 'addon_title_details.dart';
import 'catalog_projection.dart';

/// "NZB kitaplığım": kitaplık klasöründeki (ve Windows/Linux'ta eklenen
/// klasörlerdeki) NZB'leri afiş ızgarası olarak gösterir; dokununca oynatır.
class LocalLibraryScreen extends StatefulWidget {
  const LocalLibraryScreen({
    super.key,
    required this.onPlay,
    this.store,
    this.metadata,
    this.addonSession,
    this.catalogHome = false,
    this.cinematicHome = false,
    this.televisionHome = false,
    this.cinematicTrendLoader,
    this.managementOnly = false,
    this.onSettings,
    this.onProfiles,
    this.historyContent,
    this.homeContinue,
  });

  final Future<void> Function(String nzbPath) onPlay;

  /// Testler için; null ise varsayılanlar kullanılır.
  final LocalLibraryStore? store;
  final MetadataService? metadata;
  /// Optional injected fixture; the screen owns its session lifecycle.
  final AddonCatalogSession? addonSession;
  final bool catalogHome;
  final bool cinematicHome;
  final bool televisionHome;
  final Future<List<int>> Function()? cinematicTrendLoader;
  final bool managementOnly;
  final Future<void> Function()? onSettings;
  final VoidCallback? onProfiles;
  final Widget? historyContent;

  /// Marea home: "continue watching" hero + rail, built by the app shell
  /// (which owns playback history). Null when nothing is in progress.
  final Widget? homeContinue;

  @override
  State<LocalLibraryScreen> createState() => _LocalLibraryScreenState();
}

enum _LibrarySort { nameAsc, nameDesc, yearDesc, yearAsc, rating }

class _LocalLibraryScreenState extends State<LocalLibraryScreen>
    with WidgetsBindingObserver {
  late final LocalLibraryStore _store = widget.store ?? LocalLibraryStore.shared;
  late final MetadataService _metadata = widget.metadata ?? MetadataService.shared;
  final Map<String, Future<MediaMetadata?>> _meta = {};
  AddonCatalogSession? _addons;
  bool get _addonCatalogEnabled => (addonsPreviewEnabled || widget.addonSession != null) &&
      widget.catalogHome && !widget.managementOnly &&
      (!widget.televisionHome || PlayerLauncher.supportsDirectVideo);

  final Map<String, MediaMetadata> _addonResolved = {};
  final Map<AddonTitle, MediaMetadata> _addonFallback = {};
  final Set<String> _addonMetadataAttempted = {};
  final Map<String, AddonTitle> _addonMetadataQueue = {};
  final Map<String, MediaMetadata> _pendingAddonMetadata = {};
  List<AddonTitle> _knownMovies = const [];
  List<AddonTitle> _knownSeries = const [];
  Object? _addonScope;
  String? _addonLanguage;
  int _addonGeneration = 0;
  int _addonRevision = 0;
  bool _addonIndexing = false;
  Timer? _addonSnapshotTimer;
  Object? _addonPresentationStatus;
  bool _checkingAddonScope = false;
  int _accountAddonCheck = 0;
  bool _warmingAddonCache = false;
  int _cachedMoviePosition = 0, _cachedSeriesPosition = 0;
  final _localIdentityMemo = CatalogProjection<({ExactCatalogIndex<LocalLibraryItem> movies, ExactCatalogIndex<LocalSeries> series})>();
  final _addonIdentityMemo = CatalogProjection<({ExactCatalogIndex<AddonTitle> movies, ExactCatalogIndex<AddonTitle> series})>();
  final _addonOnlyMemo = CatalogProjection<({List<AddonTitle> movies, List<AddonTitle> series})>();

  String _addonKey(AddonTitle title) => 'addon:${title.type}:${title.id}';
  List<AddonTitle> _knownAddons(String type) =>
      type == 'movie' ? _knownMovies : _knownSeries;

  int? _addonYear(AddonTitle title) => int.tryParse(
      RegExp(r'[0-9]{4}').firstMatch(title.releaseInfo ?? '')?.group(0) ?? '');

  MediaMetadata _addonData(AddonTitle title) =>
      _addonResolved[_addonKey(title)] ?? _addonFallback.putIfAbsent(title, () => MediaMetadata(
        title: title.name, year: _addonYear(title), overview: title.description,
        posterPath: title.poster?.toString(),
        imdbId: title.identityImdb, tmdbId: title.identityTmdb?.toString(),
        mediaType: title.type == 'series' ? 'tv' : 'movie',
      ));

  ({String? imdb, int? tmdb}) _addonIdentity(AddonTitle title) {
    final data = _addonResolved[_addonKey(title)];
    return (imdb: title.identityImdb ?? data?.imdbId,
        tmdb: title.identityTmdb ?? int.tryParse(data?.tmdbId ?? ''));
  }

  void _invalidateAddonMetadata() {
    _addonGeneration++;
    _addonResolved.clear();
    _pendingAddonMetadata.clear();
    _addonFallback.clear();
    _addonMetadataAttempted.clear();
    _addonMetadataQueue.clear();
    _cachedMoviePosition = 0;
    _cachedSeriesPosition = 0;
    _addonRevision++;
  }

  Object _addonStatus(AddonCatalogSession? session) => (
    session?.manifest, session?.connecting, session?.connectionError,
    session?.syncing, session?.searching, session?.cacheWarning,
    session?.selected['movie'], session?.selected['series'],
    // Browse already has a stable syncing indicator; per-page busy changes
    // must not defeat the projection throttle.
    _visibleAddonBusy(session, 'movie'), _visibleAddonBusy(session, 'series'),
    session?.errors['movie'], session?.errors['series'],
    session?.searches['movie'], session?.searches['series'],
    _searchCursor(session, 'movie'), _searchCursor(session, 'series'),
  );

  bool _visibleAddonBusy(AddonCatalogSession? session, String type) =>
      session?.syncing == true && session?.searching != true
          ? false : session?.busy.contains(type) == true;

  int? _searchCursor(AddonCatalogSession? session, String type) =>
      (session?.searches[type] ?? '').isNotEmpty ? session?.next[type] : null;

  void _addonChanged() {
    if (!mounted || _checkingAddonScope) return;
    final session = _addons;
    final scopeChanged = session?.scopeKey != _addonScope;
    final movies = session?.knownTitles('movie') ?? const <AddonTitle>[];
    final series = session?.knownTitles('series') ?? const <AddonTitle>[];
    final changed = !identical(_knownMovies, movies) || !identical(_knownSeries, series);
    final statusChanged = _addonStatus(session) != _addonPresentationStatus;
    // Search, account switches, initial cache, errors and completion must be
    // visible immediately. Only routine browse-page snapshots are batched.
    final initial = _knownMovies.isEmpty && _knownSeries.isEmpty;
    if (!scopeChanged && !statusChanged && !changed) return;
    if (!scopeChanged && !statusChanged && !initial &&
        session?.syncing == true && session?.searching != true) {
      _addonSnapshotTimer ??= Timer(const Duration(milliseconds: 1500),
          _publishAddonState);
      return;
    }
    _publishAddonState();
  }

  void _publishAddonState() {
    _addonSnapshotTimer?.cancel();
    _addonSnapshotTimer = null;
    if (!mounted || _checkingAddonScope) return;
    final session = _addons;
    final scope = session?.scopeKey;
    final movies = session?.knownTitles('movie') ?? const <AddonTitle>[];
    final series = session?.knownTitles('series') ?? const <AddonTitle>[];
    if (scope != _addonScope) {
      _addonScope = scope;
      _invalidateAddonMetadata();
    }
    if (!identical(_knownMovies, movies) || !identical(_knownSeries, series)) {
      _knownMovies = movies;
      _knownSeries = series;
      // Preserve memoized fallbacks for unchanged titles on appended pages.
      // Bound the old-object cache across provider replacements/searches.
      if (_addonFallback.length > (movies.length + series.length) * 2 + 1000) {
        _addonFallback.clear();
      }
      _addonRevision++;
    }
    _addonPresentationStatus = _addonStatus(session);
    setState(() {});
    unawaited(_warmAddonCache());
  }

  /// Restore already-known exact metadata from the existing disk cache
  /// without asking TMDB for every title. Cursor advances only over new
  /// immutable snapshot entries and yields between bounded chunks.
  Future<void> _warmAddonCache() async {
    if (_warmingAddonCache || !mounted || !_foreground || _checkingAddonScope) return;
    if (_cachedMoviePosition >= _knownMovies.length &&
        _cachedSeriesPosition >= _knownSeries.length) return;
    _warmingAddonCache = true;
    final generation = _addonGeneration;
    try {
      await _metadata.ensureReady();
      if (!_metadata.isActive || !mounted || generation != _addonGeneration) return;
      var processed = 0;
      while (mounted && _foreground && generation == _addonGeneration &&
          (_cachedMoviePosition < _knownMovies.length || _cachedSeriesPosition < _knownSeries.length)) {
        final title = _cachedMoviePosition < _knownMovies.length
            ? _knownMovies[_cachedMoviePosition++] : _knownSeries[_cachedSeriesPosition++];
        final key = _addonKey(title);
        if (!_addonResolved.containsKey(key) && !_pendingAddonMetadata.containsKey(key)) {
          final data = _metadata.cachedExactTitle(
            tmdbId: title.identityTmdb, imdbId: title.identityImdb,
            mediaType: title.type == 'series' ? 'tv' : 'movie',
            language: _addonLanguage ?? _language,
          );
          if (data != null) {
            _addonMetadataAttempted.add(key);
            _pendingAddonMetadata[key] = data.copyWith(
                posterPath: data.posterUrl() == null ? title.poster?.toString() : null,
                title: data.title ?? title.name, overview: data.overview ?? title.description);
            _scheduleMetadataFlush();
          }
        }
        if (++processed % 256 == 0) await Future<void>.delayed(Duration.zero);
      }
    } catch (_) {
      // Cached metadata is optional; the catalog's own titles stay available.
    } finally {
      _warmingAddonCache = false;
      if (mounted && _foreground && generation != _addonGeneration) {
        unawaited(_warmAddonCache());
      }
    }
  }

  /// Browsing the provider's metadata is cheap. Never fan out a TMDB request
  /// for every page entry. Only actual visible cards/explicit details enqueue
  /// enrichment, one at a time; the exact-ID cache is reused.
  void _requestAddonMetadata(AddonTitle title) {
    if (!mounted || !_foreground || !_postersAvailable || !_metadata.isActive) return;
    final language = _language;
    _addonLanguage ??= language;
    final key = _addonKey(title);
    if (_addonResolved.containsKey(key) || _pendingAddonMetadata.containsKey(key)) return;
    if ((title.identityTmdb == null && title.identityImdb == null) ||
        !_addonMetadataAttempted.add(key)) return;
    _addonMetadataQueue[key] = title;
    if (!_addonIndexing) unawaited(_drainAddonMetadata());
  }

  Future<void> _drainAddonMetadata() async {
    if (_addonIndexing || !mounted) return;
    _addonIndexing = true;
    final generation = _addonGeneration;
    final language = _addonLanguage!;
    try {
      while (mounted && _foreground && generation == _addonGeneration &&
          _addonMetadataQueue.isNotEmpty) {
        final next = _addonMetadataQueue.values.first;
        final key = _addonKey(next);
        _addonMetadataQueue.remove(key);
        final mediaType = next.type == 'series' ? 'tv' : 'movie';
        final tmdb = next.identityTmdb;
        final imdb = next.identityImdb;
        MediaMetadata? data;
        try {
          data = tmdb != null && tmdb > 0
            ? await _metadata.lookupById(tmdbId: tmdb, mediaType: mediaType, language: language)
            : imdb != null
                ? await _metadata.lookupByImdbId(imdbId: imdb, mediaType: mediaType, language: language)
                : null;
        } catch (_) {}
        if (mounted && generation == _addonGeneration && data != null &&
            (imdb == null || data.imdbId == null || data.imdbId == imdb)) {
          _pendingAddonMetadata[key] = data.copyWith(
              posterPath: data.posterUrl() == null ? next.poster?.toString() : null,
              title: data.title ?? next.name, overview: data.overview ?? next.description);
          _scheduleMetadataFlush();
        }
      }
    } finally {
      _addonIndexing = false;
      if (mounted && _foreground && _addonMetadataQueue.isNotEmpty) {
        unawaited(_drainAddonMetadata());
      }
    }
  }

  ({ExactCatalogIndex<LocalLibraryItem> movies, ExactCatalogIndex<LocalSeries> series}) _localIdentities() =>
      _localIdentityMemo.get((_movies, _series, _resolvedVersion), () {
    final movies = ExactCatalogIndex<LocalLibraryItem>();
    final series = ExactCatalogIndex<LocalSeries>();
    for (final versions in _movieGroups().values) {
      final item = versions.first;
      final data = _resolved[_movieKey(item)];
      movies.add(item, imdb: data?.imdbId,
          tmdb: item.tmdbId ?? int.tryParse(data?.tmdbId ?? ''));
    }
    for (final item in _seriesGroups()) {
      final data = _resolved[_seriesKey(item)];
      series.add(item, imdb: data?.imdbId,
          tmdb: item.tmdbId ?? int.tryParse(data?.tmdbId ?? ''));
    }
    return (movies: movies, series: series);
  });

  ({ExactCatalogIndex<AddonTitle> movies, ExactCatalogIndex<AddonTitle> series}) _addonIdentities() =>
      _addonIdentityMemo.get(_addonRevision, () {
    ExactCatalogIndex<AddonTitle> build(List<AddonTitle> titles) {
      final index = ExactCatalogIndex<AddonTitle>();
      for (final title in titles) {
        final identity = _addonIdentity(title);
        index.add(title, imdb: identity.imdb, tmdb: identity.tmdb);
      }
      return index;
    }
    return (movies: build(_knownMovies), series: build(_knownSeries));
  });

  List<AddonTitle> _addonOnly(String type) {
    final view = _addonOnlyMemo.get((_movies, _series, _resolvedVersion, _addonRevision), () {
      final local = _localIdentities();
      List<AddonTitle> unmatched<T>(List<AddonTitle> titles, ExactCatalogIndex<T> localIndex) {
        final external = ExactCatalogIndex<AddonTitle>();
        final unmatchedTitles = <AddonTitle>[];
        for (final title in titles) {
          final identity = _addonIdentity(title);
          final matched = localIndex.find(imdb: identity.imdb, tmdb: identity.tmdb) != null ||
              external.find(imdb: identity.imdb, tmdb: identity.tmdb) != null;
          if (!matched) {
            external.add(title, imdb: identity.imdb, tmdb: identity.tmdb);
            unmatchedTitles.add(title);
          }
        }
        return unmatchedTitles;
      }
      return (movies: unmatched(_knownMovies, local.movies),
          series: unmatched(_knownSeries, local.series));
    });
    return type == 'movie' ? view.movies : view.series;
  }

  Widget _addonTile(BuildContext context, AddonTitle title, {FocusNode? focusNode}) {
    _requestAddonMetadata(title);
    final data = _addonData(title);
    return _PosterTile(key: ValueKey(_addonKey(title)), focusNode: focusNode,
      metadata: Future.value(data), fallbackTitle: title.name,
      subtitle: data.year?.toString(),
      icon: title.type == 'movie' ? Icons.movie_outlined : Icons.tv_rounded,
      onTap: () => _openAddon(context, title));
  }

  Future<void> _restoreAddons() async {
    final session = _addons;
    if (session == null) return;
    await session.restore();
    if (mounted) await _loadAddonInitial();
  }

  Future<void> _loadAddonInitial() async {
    final session = _addons;
    if (session != null) await session.syncCatalogs();
  }

  Future<void> _resumeAddons({int? accountCheck}) async {
    final session = _addons;
    if (session == null) return;
    await session.restoreIfChanged();
    if (mounted && identical(session, _addons) &&
        (accountCheck == null || accountCheck == _accountAddonCheck)) {
      if (accountCheck != null) _checkingAddonScope = false;
      if (!_checkingAddonScope) {
        _addonChanged();
        await session.syncCatalogs();
      }
    }
  }

  AddonTitle? _movieAddon(LocalLibraryItem item, [MediaMetadata? metadata]) {
    final data = metadata ?? _resolved[_movieKey(item)];
    return _addonIdentities().movies.find(imdb: data?.imdbId,
        tmdb: item.tmdbId ?? int.tryParse(data?.tmdbId ?? ''));
  }

  AddonTitle? _seriesAddon(LocalSeries item, [MediaMetadata? metadata]) {
    final data = metadata ?? _resolved[_seriesKey(item)];
    return _addonIdentities().series.find(imdb: data?.imdbId,
        tmdb: item.tmdbId ?? int.tryParse(data?.tmdbId ?? ''));
  }

  void _openAddon(BuildContext pageContext, AddonTitle title) {
    final session = _addons;
    final uri = session?.uri;
    final manifest = session?.manifest;
    if (session == null || uri == null || manifest == null) return;
    _requestAddonMetadata(title);
    final data = _addonData(title);
    Navigator.of(pageContext).push(MaterialPageRoute<void>(
      builder: (_) => MareaAmbient(
        tint: mareaAmbientTint(pageContext, data.title ?? title.name),
        center: const Alignment(0, -.9),
        child: AddonTitleDetails(client: session.client, uri: uri,
          manifest: manifest, title: title,
          tmdbId: int.tryParse(data.tmdbId ?? ''),
          headerBuilder: (actions) => _MediaDetailsHeader(
            tvActionsWidth: title.type == 'series' ? 760 : 520,
            data: data, title: data.title ?? title.name, fallbackYear: data.year,
            icon: title.type == 'movie' ? Icons.movie_outlined : Icons.tv_rounded,
            actions: actions,
          )),
      ),
    ));
  }

  /// A user can always keep the chosen local quality; automatic selection
  /// prefers a strictly higher announced external resolution, otherwise local.
  Future<void> _playBestSource(BuildContext pageContext, AddonTitle? title,
      LocalLibraryItem local, Future<void> Function(LocalLibraryItem) playLocal) async {
    final session = _addons;
    final uri = session?.uri;
    final manifest = session?.manifest;
    if (session == null || uri == null || manifest == null || title == null ||
        !PlayerLauncher.supportsDirectVideo) {
      await playLocal(local);
      return;
    }
    try {
      var videoId = title.id;
      if (title.type == 'series') {
        final episodes = await session.client.episodes(uri, manifest, title);
        final episode = episodes.where((e) => e.season == local.season &&
            e.episode == local.episode).firstOrNull;
        if (episode == null) {
          if (pageContext.mounted) await playLocal(local);
          return;
        }
        videoId = episode.id;
      }
      final streams = await session.client.streams(uri, manifest, title.type, videoId);
      if (!pageContext.mounted) return;
      final rank = versionInfoFor(local).rank.clamp(0, 4).toInt();
      final resolution = const [0, 480, 720, 1080, 2160][rank];
      final best = higherResolutionAddon(streams, resolution);
      if (best != null) {
        await playAddonStream(pageContext, best, title.name);
      } else {
        await playLocal(local);
      }
    } on AddonCatalogException {
      if (pageContext.mounted) await playLocal(local);
    }
  }

  List<LocalLibraryItem> _movies = const [];
  List<LocalSeries> _series = const [];
  bool _loading = true;
  List<int> _cinematicChart = const [];
  List<SagaDefinition> _cinematicSagas = const [];
  String? _cinematicDay;
  String? _cinematicHeroDay;
  List<String> _cinematicHeroKeys = const [];
  int _cinematicGeneration = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = _language;
    if (_addonLanguage != language) {
      _addonLanguage = language;
      _invalidateAddonMetadata();
    }
    if (widget.cinematicHome) unawaited(_loadCinematic());
  }

  Future<void> _loadCinematic() async {
    final language = _spanish ? 'es-ES' : 'en-US';
    final day = '${DateTime.now().toIso8601String().substring(0, 10)}:$language';
    if (_cinematicDay == day) return;
    _cinematicDay = day;
    final generation = ++_cinematicGeneration;
    try {
      final definitions = await SagaDefinition.load();
      if (mounted && generation == _cinematicGeneration) {
        setState(() => _cinematicSagas = definitions);
      }
    } catch (_) {}
    final service = CatalogService();
    try {
      final chart = await (widget.cinematicTrendLoader?.call() ??
          service.trendingMovieIds(language: language));
      if (mounted && generation == _cinematicGeneration) {
        setState(() => _cinematicChart = chart);
      }
    } catch (_) {
      // Cached local metadata still drives the remainder of the home.
    } finally { service.dispose(); }
  }
  bool _refreshing = false;
  bool _busy = false;
  bool _postersAvailable = true;
  final _searchController = TextEditingController();
  bool get _tvCatalog => widget.televisionHome || MareaTv.enabled || _store.isNativeTv;
  final _tvSearchFocus = FocusNode(debugLabel: 'TV search');
  final _tvHomeFocus = FocusNode(debugLabel: 'TV cinematic home');
  late final _tvNavNodes = <FocusNode>[
    _tvHomeFocus,
    for (final name in ['movies', 'series', 'list', 'history', 'sagas', 'search', 'profiles', 'settings'])
      FocusNode(debugLabel: 'TV nav $name'),
  ];
  final _tvContentFocus = FocusNode(debugLabel: 'TV catalog content',
    canRequestFocus: false, skipTraversal: true);
  final _tvMovieFirst = FocusNode(debugLabel: 'TV first movie');
  final _tvSeriesFirst = FocusNode(debugLabel: 'TV first series');
  final _tvMovieScroll = ScrollController();
  final _tvSeriesScroll = ScrollController();
  final Map<String, MediaMetadata> _resolved = {};
  Timer? _metadataRefresh;
  final Map<String, MediaMetadata> _pendingMetadata = {};
  Timer? _metadataIndexDelay;
  int _completedIndexGeneration = -1;
  int _generation = 0;
  bool _indexing = false;
  String _query = '';
  _LibrarySort _sort = _LibrarySort.nameAsc;
  // 0 catalog · 1 continue watching · 2 my list · 4 home (catalogHome only).
  late int _destination = widget.catalogHome ? _home : 0;
  static const _home = 4;
  // Colour of the title in front of the home carousel (Bajamar ambient).
  final ValueNotifier<Color?> _homeTint = ValueNotifier(null);
  // Catalog tab requested from a home "See all" link (0 movies, 1 series).
  int _catalogTab = 0;
  int _catalogTabRequest = 0;
  Set<String> _favorites = <String>{};
  Set<String> _watchedSeriesPaths = const {};
  int _watchGeneration = 0;

  int _favoriteGeneration = 0;
  void _onProfileChanged() {
    if (!mounted) return;
    unawaited(_refreshWatched());
    unawaited(_refreshFavorites());
  }

  void _onAccountChanged() {
    if (!mounted) return;
    setState(() {
      _favorites = {};
      _watchedSeriesPaths = const {};
    });
    _onProfileChanged();
    if (_addons != null) {
      _checkingAddonScope = true;
      _addonSnapshotTimer?.cancel();
      _addonSnapshotTimer = null;
      _addonPresentationStatus = null;
      final check = ++_accountAddonCheck;
      _addons!.pauseSync();
      setState(() {
        _addonScope = null;
        _knownMovies = const [];
        _knownSeries = const [];
        _invalidateAddonMetadata();
      });
      unawaited(_resumeAddons(accountCheck: check));
    }
  }

  Future<void> _refreshFavorites() async {
    final generation = ++_favoriteGeneration;
    try {
      final favorites = await _store.loadFavorites();
      if (mounted && generation == _favoriteGeneration && !setEquals(_favorites, favorites)) {
        setState(() => _favorites = favorites);
      }
    } catch (_) {}
  }
  void _onWatchedChanged() => unawaited(_refreshWatched());

  Future<void> _refreshWatched() async {
    final generation = ++_watchGeneration;
    try {
      final entries = await WatchedEpisodeStore().load();
      if (mounted && generation == _watchGeneration) {
        final paths = entries.map((e) => e.nzbPath).toSet();
        if (!setEquals(_watchedSeriesPaths, paths)) setState(() => _watchedSeriesPaths = paths);
      }
    } catch (_) {}
  }

  String _seriesSubtitle(LocalSeries series) {
    final state = LibraryWatchState(series.episodes, _watchedSeriesPaths);
    if (state.allAvailableWatched) return _label('✓ Todos vistos', '✓ All watched');
    if (state.watched.isNotEmpty) {
      return _label('${state.watched.length}/${state.available.length} vistos',
          '${state.watched.length}/${state.available.length} watched');
    }
    return AppLocalizations.of(context).libraryEpisodes('${series.episodeCount}');
  }
  Map<String, int> _arrivals = const {};
  // Quick filters (catalog and My list). Resolution uses _qualityRank:
  // 4 = 4K, 3 = 1080p. Quality applies to movies only (it varies per episode).
  int? _resolutionFilter;
  bool _hdrFilter = false;
  String? _genreFilter;
  int? _decadeFilter;
  Timer? _syncTimer;
  String? _syncSignature;
  bool _polling = false;
  bool _openingSettings = false;
  bool _foreground = true;
  bool _reloadPending = false;
  bool _snapshotTried = false;
  int _resolvedVersion = 0;
  Object? _viewCacheKey;
  ({
    Map<String, List<LocalLibraryItem>> groups,
    List<LocalLibraryItem> movies,
    List<LocalSeries> series,
    int movieTotal,
    int seriesTotal,
  })? _viewCache;
  Object? _groupsCacheKey;
  Map<String, List<LocalLibraryItem>>? _groupsCache;

  String _movieFavorite(LocalLibraryItem item) => 'favorite:${_movieGroupKey(item)}';
  String _seriesFavorite(LocalSeries series) => 'favorite:series:${series.key}';

  bool _isSeriesFavorite(LocalSeries series) =>
      _favorites.contains(_seriesFavorite(series)) ||
      series.aliases.any((key) => _favorites.contains('favorite:series:$key'));

  Future<bool> _toggleSeriesFavorite(LocalSeries series) async {
    final selected = _isSeriesFavorite(series);
    final next = Set<String>.of(_favorites);
    if (selected) {
      next.remove(_seriesFavorite(series));
      for (final key in series.aliases) {
        next.remove('favorite:series:$key');
      }
    } else {
      next.add(_seriesFavorite(series));
    }
    await _store.saveFavorites(next, baseline: _favorites);
    if (mounted) setState(() => _favorites = next);
    return !selected;
  }

  Object? _seriesGroupsCacheKey;
  List<LocalSeries>? _seriesGroupsCache;

  List<LocalSeries> _seriesGroups() {
    final key = (_series, _resolvedVersion);
    final cached = _seriesGroupsCache;
    if (cached != null && _seriesGroupsCacheKey == key) return cached;
    final ids = <String, int>{};
    for (final series in _series) {
      final id = int.tryParse(_resolved[_seriesKey(series)]?.tmdbId ?? '');
      if (id != null && id > 0) ids[series.key] = id;
    }
    _seriesGroupsCacheKey = key;
    return _seriesGroupsCache = mergeResolvedSeries(_series, ids);
  }

  bool _isMovieFavorite(LocalLibraryItem item) =>
      _favorites.contains(_movieFavorite(item)) ||
      _favorites.contains('favorite:${_movieKey(item)}');

  Future<bool> _toggleFavorite(String key, {String? oldKey}) async {
    final selected = _favorites.contains(key) ||
        (oldKey != null && _favorites.contains(oldKey));
    final next = Set<String>.of(_favorites);
    if (selected) {
      next.remove(key);
      if (oldKey != null) next.remove(oldKey);
    } else {
      next.add(key);
    }
    await _store.saveFavorites(next, baseline: _favorites);
    if (mounted) setState(() => _favorites = next);
    return !selected;
  }

  Future<void> _pollFolder() async {
    if (!mounted || !_foreground || _loading || _busy || _polling || _openingSettings ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _polling = true;
    try {
      final signature = await _store.syncSignature();
      if (mounted && _foreground && !_busy && !_loading &&
          ModalRoute.of(context)?.isCurrent == true &&
          signature != _syncSignature) {
        await _reload();
      }
    } catch (_) {
      // Retry on the next foreground poll.
    } finally {
      _polling = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      unawaited(_resumeAddons());
      if (_addonMetadataQueue.isNotEmpty) unawaited(_drainAddonMetadata());
      unawaited(_warmAddonCache());
      if (!widget.managementOnly && !_indexing) _scheduleLocalIndex(_generation);
    } else {
      _addons?.pauseSync();
      _metadataIndexDelay?.cancel();
    }
    if (_foreground && widget.cinematicHome) unawaited(_loadCinematic());
    if (_foreground && _store.supportsSyncFolder) {
      unawaited(_pollFolder());
    }
  }

  Future<void> _openSettings() async {
    final callback = widget.onSettings;
    if (callback == null || _openingSettings) return;
    _openingSettings = true;
    try {
      await callback();
      if (mounted) {
        if (_addons != null) _invalidateAddonMetadata();
        if (mounted) unawaited(_resumeAddons());
        await _reload();
        if (mounted && widget.cinematicHome) {
          _cinematicDay = null;
          unawaited(_loadCinematic());
        }
      }
    } finally {
      _openingSettings = false;
    }
  }

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  String _label(String es, String en) => _spanish ? es : en;

  // Normalising is called O(n log n) times while sorting; with tens of
  // thousands of titles it dominated every rebuild. Cache per raw string.
  final Map<String, String> _normalized = {};

  String _normalizeTitle(String value) {
    final cached = _normalized[value];
    if (cached != null) return cached;
    if (_normalized.length > 200000) _normalized.clear();
    return _normalized[value] = _normalizeUncached(value);
  }

  String _normalizeUncached(String value) {
    var result = value.toLowerCase();
    const accents = {
      'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u',
      'ü': 'u', 'à': 'a', 'è': 'e', 'ì': 'i', 'ò': 'o', 'ù': 'u',
      'ä': 'a', 'ë': 'e', 'ï': 'i', 'ö': 'o',
    };
    accents.forEach((from, to) => result = result.replaceAll(from, to));
    return result.replaceAll(RegExp(r'[._\s]+'), ' ').trim();
  }

  String _movieKey(LocalLibraryItem item) => 'movie:${item.nzbPath}';
  String _seriesKey(LocalSeries series) => 'series:${series.key}';

  String _seriesTitle(LocalSeries series) => series.title.isNotEmpty
      ? series.title
      : 'TMDB ${series.tmdbId ?? ''}';

  bool _matches(String key, String fallback) {
    final query = _normalizeTitle(_query);
    if (query.isEmpty) return true;
    final data = _resolved[key];
    return _normalizeTitle(data?.title ?? fallback).contains(query) ||
        _normalizeTitle(fallback).contains(query);
  }

  int _compare(String aKey, String aTitle, int? aYear,
      String bKey, String bTitle, int? bYear) {
    final a = _resolved[aKey];
    final b = _resolved[bKey];
    final titleOrder = _normalizeTitle(a?.title ?? aTitle)
        .compareTo(_normalizeTitle(b?.title ?? bTitle));
    final ay = a?.year ?? aYear;
    final by = b?.year ?? bYear;
    int order;
    switch (_sort) {
      case _LibrarySort.nameAsc:
        order = titleOrder;
        break;
      case _LibrarySort.nameDesc:
        order = -titleOrder;
        break;
      case _LibrarySort.yearDesc:
      case _LibrarySort.yearAsc:
        if (ay == null || by == null) {
          order = ay == by ? 0 : (ay == null ? 1 : -1);
        } else {
          order = _sort == _LibrarySort.yearDesc
              ? by.compareTo(ay)
              : ay.compareTo(by);
        }
        break;
      case _LibrarySort.rating:
        final ar = a?.tmdbRating;
        final br = b?.tmdbRating;
        if (ar == null || br == null) {
          order = ar == br ? 0 : (ar == null ? 1 : -1);
        } else {
          order = br.compareTo(ar);
        }
        break;
    }
    if (order != 0) return order;
    if (titleOrder != 0) return titleOrder;
    return aKey.compareTo(bKey);
  }

  // Let visible cards enqueue their metadata before the low-concurrency
  // local background index (needed for official-title search and filters).
  void _scheduleLocalIndex(int generation) {
    if (!_postersAvailable || _movies.length + _series.length == 0 ||
        _completedIndexGeneration == generation) return;
    _metadataIndexDelay?.cancel();
    _metadataIndexDelay = Timer(const Duration(milliseconds: 750), () {
      _metadataIndexDelay = null;
      if (mounted && _foreground && generation == _generation && !_indexing) {
        unawaited(_indexMetadata(generation));
      }
    });
  }

  Future<void> _indexMetadata(int generation) async {
    if (!mounted || !_foreground || generation != _generation || !_postersAvailable) return;
    final movies = _movies, series = _series;
    final total = movies.length + series.length;
    if (total == 0) return;
    setState(() => _indexing = true);
    var next = 0;
    Future<void> worker() async {
      while (mounted && _foreground && generation == _generation && next < total) {
        final index = next++;
        if (index < movies.length) {
          await _movieMeta(movies[index]);
        } else {
          await _seriesMeta(series[index - movies.length]);
        }
        // Cached futures can resolve synchronously in very large libraries;
        // periodically yield to the event loop so scrolling and input win.
        if (index % 32 == 0) await Future<void>.delayed(Duration.zero);
      }
    }
    await Future.wait(List.generate(2, (_) => worker()));
    if (mounted && generation == _generation) {
      _flushMetadata();
      if (next >= total) _completedIndexGeneration = generation;
      setState(() => _indexing = false);
    }
  }

  void _scheduleMetadataFlush() {
    final count = _movies.length + _series.length + _knownMovies.length + _knownSeries.length;
    _metadataRefresh ??= Timer(Duration(milliseconds: count > 3000 ? 1200 : 250), _flushMetadata);
  }

  void _flushMetadata() {
    _metadataRefresh?.cancel();
    _metadataRefresh = null;
    if (!mounted || (_pendingMetadata.isEmpty && _pendingAddonMetadata.isEmpty)) return;
    // Publish values and their projection revision atomically. A parent
    // rebuild must never observe new identity data with an older group index.
    setState(() {
      if (_pendingMetadata.isNotEmpty) {
        _resolved.addAll(_pendingMetadata);
        _pendingMetadata.clear();
        _resolvedVersion++;
      }
      if (_pendingAddonMetadata.isNotEmpty) {
        _addonResolved.addAll(_pendingAddonMetadata);
        _pendingAddonMetadata.clear();
        _addonRevision++;
      }
    });
  }

  Future<MediaMetadata?> _trackMetadata(
      String key, Future<MediaMetadata?> Function() load) async {
    final generation = _generation;
    final result = await load();
    if (mounted && generation == _generation && result != null) {
      _pendingMetadata[key] = result;
      _scheduleMetadataFlush();
    }
    return result;
  }

  Future<void> _openTvSearch() async {
    final query = await showDialog<String>(
      context: context,
      builder: (context) => _TvLibrarySearchDialog(
        initialQuery: _query,
        title: _label('Buscar por nombre', 'Search by title'),
        cancel: _label('Cancelar', 'Cancel'),
        search: _label('Buscar', 'Search'),
      ),
    );
    if (!mounted) return;
    if (query != null) {
      _searchController.text = query;
      setState(() => _query = query);
      if (_destination == 0) unawaited(_searchAddons(query));
    }
    _tvSearchFocus.requestFocus();
  }

  // The keyboard must never take focus while browsing. Down on the search
  // button goes straight to the first result in the current tab.
  bool _focusFirstTvPoster(BuildContext context, int movieCount, int seriesCount) {
    final isSeries = DefaultTabController.of(context).index == 1;
    if ((isSeries ? seriesCount : movieCount) == 0) return false;
    final node = isSeries ? _tvSeriesFirst : _tvMovieFirst;
    final scroll = isSeries ? _tvSeriesScroll : _tvMovieScroll;
    if (scroll.hasClients && scroll.offset != 0) scroll.jumpTo(0);
    if (node.context != null && node.canRequestFocus) {
      node.requestFocus();
      return true;
    }
    if (!scroll.hasClients) return false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tvSearchFocus.hasFocus &&
          node.context != null && node.canRequestFocus) {
        node.requestFocus();
      }
    });
    return true;
  }

  Widget _libraryControls(BuildContext context, int movieCount, int seriesCount, int movieTotal, int seriesTotal) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_tvCatalog)
            Row(
              children: [
                Expanded(
                  child: Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onKeyEvent: (_, event) {
                      if (widget.televisionHome && _tvSearchFocus.hasFocus &&
                          event is KeyDownEvent &&
                          event.logicalKey == LogicalKeyboardKey.arrowUp) {
                        _tvNavNodes[_destination == 2 ? 3 : _catalogTab + 1].requestFocus();
                        return KeyEventResult.handled;
                      }
                      if (_tvSearchFocus.hasFocus &&
                          event is KeyDownEvent &&
                          event.logicalKey == LogicalKeyboardKey.arrowDown &&
                          _focusFirstTvPoster(context, movieCount, seriesCount)) {
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    child: OutlinedButton.icon(
                      focusNode: _tvSearchFocus,
                      style: widget.televisionHome ? OutlinedButton.styleFrom(
                        alignment: Alignment.centerLeft,
                      ) : null,
                      onPressed: _openTvSearch,
                      icon: const Icon(Icons.search),
                      label: Text(_query.isEmpty
                          ? _label('Buscar por nombre...', 'Search by title...')
                          : _query, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ),
                if (_query.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: _label('Borrar búsqueda', 'Clear search'),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                      _tvSearchFocus.requestFocus();
                    },
                  ),
              ],
            )
          else
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            onSubmitted: (value) { if (_addons?.manifest != null && _destination == 0) {
              unawaited(_searchAddons(value));
            } },
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search),
              hintText: _label('Buscar por nombre...', 'Search by title...'),
              border: const OutlineInputBorder(),
              suffixIcon: _query.isEmpty ? null : IconButton(
                icon: const Icon(Icons.clear),
                tooltip: _label('Borrar búsqueda', 'Clear search'),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (_destination == 0)
            OutlinedButton.icon(onPressed: () => _openSagaDiscovery(),
              style: widget.televisionHome ? OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
              ) : null,
              icon: const Icon(Icons.collections_bookmark_outlined),
              label: Text(_label('Sagas y rankings', 'Sagas and rankings'))),
          _quickFilters(),
          DropdownButton<_LibrarySort>(
            isExpanded: true,
            value: _sort,
            icon: const Icon(Icons.sort),
            onChanged: (value) {
              if (value != null) setState(() => _sort = value);
            },
            items: [
              DropdownMenuItem(value: _LibrarySort.nameAsc,
                  child: Text(_label('Nombre A-Z', 'Title A-Z'))),
              DropdownMenuItem(value: _LibrarySort.nameDesc,
                  child: Text(_label('Nombre Z-A', 'Title Z-A'))),
              DropdownMenuItem(value: _LibrarySort.yearDesc,
                  child: Text(_label('Estreno: más recientes', 'Release: newest'))),
              DropdownMenuItem(value: _LibrarySort.yearAsc,
                  child: Text(_label('Estreno: más antiguos', 'Release: oldest'))),
              DropdownMenuItem(value: _LibrarySort.rating,
                  child: Text(_label('Mejor valoradas', 'Highest rated'))),
            ],
          ),
          if (_filtering)
            Text(_label(
                '$movieCount de $movieTotal películas · $seriesCount de $seriesTotal series',
                '$movieCount of $movieTotal movies · $seriesCount of $seriesTotal series'))
          else if (_query.trim().isNotEmpty || (_destination == 0 && _addons?.manifest != null))
            Text(_label('$movieCount películas · $seriesCount series',
                '$movieCount movies · $seriesCount series'),
                key: const ValueKey('fused-catalog-count')),
          if (_refreshing && !_loading) const LinearProgressIndicator(minHeight: 2),
          if (_indexing) ...[
            const LinearProgressIndicator(),
            Text(_label('Actualizando títulos y años...',
                'Updating titles and years...'),
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  /// Dış klasörü yerinde taramak yalnızca Windows/Linux'ta güvenilir:
  /// iOS/Android dosya erişimini kısıtlar, macOS uygulaması sandbox'lıdır
  /// (seçilen klasöre erişim yeniden başlatınca kaybolur). Oralarda içe
  /// aktarma kullanılır.
  static bool get _canAddFolder =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LocalLibraryStore.changes.addListener(_onLibraryChanged);
    AccountService.changes.addListener(_onAccountChanged);
    ProfileSync.shared.changes.addListener(_onProfileChanged);
    WatchedEpisodeStore.changes.addListener(_onWatchedChanged);
    unawaited(_refreshWatched());
    if (_addonCatalogEnabled) {
      _addons = (widget.addonSession ?? AddonCatalogSession())..addListener(_addonChanged);
      unawaited(_restoreAddons());
    }
    if (widget.catalogHome && _store.supportsSyncFolder) {
      _syncTimer = Timer.periodic(const Duration(seconds: 30),
          (_) => unawaited(_pollFolder()));
    }
    if (_store.cloudOnly) {
      unawaited(() async {
        await _reload();
        if (mounted) await _refreshLibrary(refreshAddon: false);
      }());
    } else {
      unawaited(_reload());
    }
  }

  @override
  void dispose() {
    // Yalnızca kendi oluşturduğumuz servisi kapatırız.
    WidgetsBinding.instance.removeObserver(this);
    _homeTint.dispose();
    _addonSnapshotTimer?.cancel();
    _addons?.removeListener(_addonChanged);
    _addons?.dispose();
    LocalLibraryStore.changes.removeListener(_onLibraryChanged);
    AccountService.changes.removeListener(_onAccountChanged);
    ProfileSync.shared.changes.removeListener(_onProfileChanged);
    WatchedEpisodeStore.changes.removeListener(_onWatchedChanged);
    _syncTimer?.cancel();
    _generation++;
    _metadataRefresh?.cancel();
    _metadataIndexDelay?.cancel();
    _addonGeneration++;
    _addonMetadataQueue.clear();
    _searchController.dispose();
    _tvSearchFocus.dispose();
    for (final node in _tvNavNodes) { node.dispose(); }
    _tvContentFocus.dispose();
    _tvMovieFirst.dispose();
    _tvSeriesFirst.dispose();
    _tvMovieScroll.dispose();
    _tvSeriesScroll.dispose();
    // The shared MetadataService outlives this screen; never dispose it.
    super.dispose();
  }

  // Titles arrived from a phone ("Enviar a la TV" / copy library).
  void _onLibraryChanged() {
    if (mounted && !_busy) unawaited(_reload());
  }

  /// Klasörleri yeniden tarar; TMDB anahtarı Ayarlar'da yeni girilmiş
  /// olabileceğinden ayarlar da yeniden okunur ve afişler yeniden sorulur.
  Future<void> _reload() async {
    if (_refreshing) {
      // Do not drop the request (e.g. after Settings or an import): run one
      // more pass when the current one finishes.
      _reloadPending = true;
      return;
    }
    _refreshing = true;
    final generation = ++_generation;
    if (!_snapshotTried && _movies.isEmpty && _series.isEmpty) {
      _snapshotTried = true;
      // Show the last valid catalog immediately; the scan below refreshes it
      // in the background without a full-screen spinner.
      List<LocalLibraryItem> cached = const [];
      try { cached = await _store.loadSnapshot(); } catch (_) {}
      if (mounted && cached.isNotEmpty && _movies.isEmpty && _series.isEmpty) {
        setState(() {
          _movies = cached.where((i) => !i.isEpisode).toList();
          _series = groupSeries(cached);
          _loading = false;
        });
      }
    }
    _metadataIndexDelay?.cancel();
    _metadataRefresh?.cancel();
    _metadataRefresh = null;
    _pendingMetadata.clear();
    if (_pendingAddonMetadata.isNotEmpty) _scheduleMetadataFlush();
    if (mounted) {
      setState(() {
      _loading = _movies.isEmpty && _series.isEmpty &&
          _knownMovies.isEmpty && _knownSeries.isEmpty;
      _indexing = false;
    });
    }
    List<LocalLibraryItem> items;
    var favorites = _favorites;
    final favoriteGeneration = _favoriteGeneration;
    String? signature;
    try {
      signature = await _store.syncSignature();
    } catch (_) {}
    try {
      favorites = await _store.loadFavorites();
    } catch (_) {}
    try {
      items = await _store.scan();
    } catch (_) {
      items = [..._movies, for (final series in _series) ...series.episodes];
      if (_store.cloudOnly) items = items.where((i) => CloudLibrary.isCloudPath(i.nzbPath)).toList();
    }
    var arrivals = _arrivals;
    if (!widget.managementOnly) {
      try { arrivals = await _store.recordCatalogArrivals(items); } catch (_) {}
    }
    var postersAvailable = false;
    try {
      await _metadata.ensureReady();
      await _metadata.reloadSettings();
      postersAvailable = _metadata.isActive;
    } catch (_) {
      // Ayarlar okunamazsa afişsiz devam edilir.
    }
    _refreshing = false;
    if (!mounted || generation != _generation) return;
    // Refreshing Cloud/local storage must not invalidate the much larger
    // fused catalog when the playable files and settings are unchanged.
    final previousItems = <String, LocalLibraryItem>{
      for (final item in _movies) item.nzbPath: item,
      for (final series in _series)
        for (final item in series.episodes) item.nzbPath: item,
    };
    bool sameItem(LocalLibraryItem item) {
      final old = previousItems[item.nzbPath];
      return old != null && old.releaseName == item.releaseName &&
          old.title == item.title && old.year == item.year &&
          old.imported == item.imported && old.folder == item.folder &&
          old.tmdbId == item.tmdbId && old.season == item.season &&
          old.episode == item.episode && old.episodeTitle == item.episodeTitle;
    }
    final catalogChanged = previousItems.length != items.length || !items.every(sameItem);
    final settingsChanged = _openingSettings || _postersAvailable != postersAvailable;
    final nextMovies = catalogChanged ? items.where((i) => !i.isEpisode).toList() : _movies;
    final nextSeries = catalogChanged ? groupSeries(items) : _series;
    setState(() {
      _syncSignature = signature;
      if (favoriteGeneration == _favoriteGeneration && !setEquals(_favorites, favorites)) {
        _favorites = favorites;
      }
      if (!mapEquals(_arrivals, arrivals)) _arrivals = arrivals;
      if (catalogChanged || settingsChanged) {
        _resolvedVersion++;
        final valid = <String>{
          for (final item in items)
            if (!item.isEpisode && sameItem(item)) _movieKey(item),
          for (final series in nextSeries) _seriesKey(series),
        };
        if (!postersAvailable || _openingSettings) {
          _resolved.clear();
        } else {
          _resolved.removeWhere((key, _) => !valid.contains(key));
        }
      } else if (_completedIndexGeneration == generation - 1) {
        _completedIndexGeneration = generation;
      }
      // Discard unfinished futures from the superseded generation, but keep
      // resolved values and their projection revision if nothing changed.
      _meta.clear();
      for (final entry in _resolved.entries) {
        _meta[entry.key] = Future<MediaMetadata?>.value(entry.value);
      }
      _movies = nextMovies;
      _series = nextSeries;
      _loading = false;
      _postersAvailable = postersAvailable;
    });
    if (postersAvailable) unawaited(_warmAddonCache());
    if (_reloadPending && mounted) {
      _reloadPending = false;
      unawaited(_reload());
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _generation) {
        if (!widget.managementOnly) _scheduleLocalIndex(generation);
      }
    });
  }

  String get _language => Localizations.localeOf(context).toLanguageTag();

  Future<MediaMetadata?> _movieMeta(LocalLibraryItem item) {
    if (!_postersAvailable) return Future.value();
    final language = _language;
    return _meta.putIfAbsent(_movieKey(item), () =>
        _trackMetadata(_movieKey(item), () async {
      try {
        final id = item.tmdbId;
        if (id != null) {
          final byId = await _metadata.lookupById(
            tmdbId: id,
            language: language,
          );
          if (byId != null) return byId;
        }
        return await _metadata.lookup(
          releaseTitle: item.releaseName,
          year: item.year,
          language: language,
        );
      } catch (_) {
        return null;
      }
    }));
  }

  Future<MediaMetadata?> _seriesMeta(LocalSeries series) {
    if (!_postersAvailable) return Future.value();
    final language = _language;
    return _meta.putIfAbsent(_seriesKey(series), () =>
        _trackMetadata(_seriesKey(series), () async {
      try {
        final id = series.tmdbId;
        if (id != null) {
          final byId = await _metadata.lookupById(
            tmdbId: id,
            mediaType: 'tv',
            language: language,
          );
          if (byId != null || series.title.isEmpty) return byId;
        }
        if (series.title.isEmpty) return null;
        return await _metadata.lookup(
          releaseTitle: series.title,
          mediaType: 'tv',
          language: language,
        );
      } catch (_) {
        return null;
      }
    }));
  }

  /// İçe aktarma filtreleri. iOS'ta file_selector uzantıları değil UTI'leri
  /// kullanır (bkz. app_shell `_nzbTypeGroups`); `.manifest.json` de
  /// seçilebilsin diye `public.json` eklenir.
  List<XTypeGroup> _importTypeGroups() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return const [
        XTypeGroup(
          label: 'NZB',
          uniformTypeIdentifiers: [
            'org.zanzibarr.nzb',
            'public.xml',
            'public.json',
            'public.data',
          ],
        ),
      ];
    }
    return const [
      XTypeGroup(label: 'NZB', extensions: ['nzb', 'json']),
    ];
  }

  Future<void> _import() async {
    if (_busy || _refreshing) return;
    setState(() => _busy = true);
    try {
      final files = await openFiles(acceptedTypeGroups: _importTypeGroups());
      if (files.isEmpty || !mounted) return;
      final count = await _store.importFiles(files);
      if (!mounted) return;
      final skipped = _store.lastSkippedDuplicates;
      _showMessage(_label('Importados: $count · Duplicados omitidos: $skipped',
          'Imported: $count · Duplicates skipped: $skipped'));
      await _reload();
    } catch (error) {
      if (!mounted) return;
      _showMessage(AppLocalizations.of(context).errorOpenNzb('$error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cleanDuplicates() async {
    if (_busy || _loading || _refreshing) return;
    setState(() => _busy = true);
    try {
      _showMessage(_label('Analizando toda la biblioteca...', 'Analyzing entire library...'));
      // Do not move an NZB that holds a playback or watched-episode record.
      final history = await PlaybackHistoryStore().load();
      final watched = await WatchedEpisodeStore().load();
      final plan = await _store.analyzeDuplicates(preferredPaths: {
        for (final entry in history) entry.nzbPath,
        for (final entry in watched) entry.nzbPath,
      });
      if (!mounted) return;
      if (plan.exactCount + plan.probableCount + plan.differentSizeCount == 0) {
        _showMessage(_label(
          'Sin copias retirables. ${plan.analyzed} archivos analizados; ${plan.protectedHistory} copias protegidas por historial.',
          'No removable copies. ${plan.analyzed} files checked; ${plan.protectedHistory} copies protected by history.'));
        return;
      }
      var exact = plan.exactCount > 0;
      var probable = plan.probableCount > 0;
      var differentSize = false;
      final selection = await showDialog<({bool exact, bool probable, bool differentSize})>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, update) {
            final total = (exact ? plan.exactCount : 0) + (probable ? plan.probableCount : 0) + (differentSize ? plan.differentSizeCount : 0);
            return AlertDialog(
              title: Text(_label('Limpieza inteligente', 'Smart cleanup')),
              content: SingleChildScrollView(child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_label('${plan.analyzed} archivos analizados', '${plan.analyzed} files checked')),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: exact,
                    onChanged: plan.exactCount == 0 ? null : (v) => update(() => exact = v ?? false),
                    title: Text(_label('Copias verificadas (${plan.exactCount})', 'Verified copies (${plan.exactCount})')),
                    subtitle: Text(_label('Mismas referencias NZB y metadatos compatibles.', 'Matching NZB references and compatible metadata.')),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: probable,
                    onChanged: plan.probableCount == 0 ? null : (v) => update(() => probable = v ?? false),
                    title: Text(_label('Copias probables (${plan.probableCount})', 'Probable copies (${plan.probableCount})')),
                    subtitle: Text(_label('Mismo nombre técnico completo y tamaños compatibles. No se ha comprobado el vídeo real.', 'Same full technical filename and compatible sizes. Video content is not verified.')),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: differentSize,
                    onChanged: plan.differentSizeCount == 0 ? null : (v) => update(() => differentSize = v ?? false),
                    title: Text(_label('Misma versión, distinto peso (${plan.differentSizeCount})', 'Same version, different size (${plan.differentSizeCount})')),
                    subtitle: Text(_label('Opcional. Coinciden los datos técnicos del nombre, no el vídeo real. Se prioriza el historial y luego el mayor tamaño conocido.', 'Optional. Technical filename matches, not verified video. History takes priority, then largest known size.')),
                  ),
                  const Divider(),
                  Text(_label('Se conserva una versión por grupo seleccionado. Las calidades y audios diferentes no se mezclan en la detección técnica.', 'One copy per selected group is kept. Different quality and audio labels are not merged by technical matching.')),
                  if (plan.protectedHistory > 0) ...[
                    const SizedBox(height: 8),
                    Text(_label('${plan.protectedHistory} copias adicionales protegidas por el historial.', '${plan.protectedHistory} additional copies protected by history.')),
                  ],
                  const SizedBox(height: 12),
                  Text(_label('Los NZB importados se mueven a la papelera recuperable. Las copias externas solo se ocultan del catálogo. No se elimina nada de la carpeta sincronizada.', 'Imported NZBs move to recoverable trash. External copies are hidden only. Nothing is deleted from the synced folder.')),
                ],
              )),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(_label('Cancelar', 'Cancel'))),
                FilledButton(onPressed: total == 0 ? null : () => Navigator.pop(dialogContext, (exact: exact, probable: probable, differentSize: differentSize)),
                  child: Text(_label('Retirar $total copias', 'Remove $total copies'))),
              ],
            );
          },
        ),
      );
      if (selection == null || !mounted) return;
      final result = await _store.applyDuplicateCleanup(plan, exact: selection.exact, probable: selection.probable, differentSize: selection.differentSize);
      if (!mounted) return;
      _showMessage(_label(
        'A papelera: ${result.moved} · Ocultas: ${result.hidden} · Omitidas: ${result.skipped}',
        'Trashed: ${result.moved} · Hidden: ${result.hidden} · Skipped: ${result.skipped}'));
      await _reload();
    } catch (error) {
      if (!mounted) return;
      _showMessage(_label('No se pudo completar la limpieza: $error', 'Cleanup failed: $error'));
      await _reload();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreCleanupTrash() async {
    if (_busy || _loading) return;
    setState(() => _busy = true);
    try {
      final count = await _store.cleanupTrashCount();
      if (!mounted) return;
      if (count == 0) {
        _showMessage(_label('La papelera está vacía.', 'Trash is empty.'));
        return;
      }
      final confirmed = await showDialog<bool>(context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_label('Papelera de limpieza', 'Cleanup trash')),
          content: Text(_label('Hay $count registros recuperables. ¿Restaurar todos? No se sobrescribirá ningún archivo existente.', 'There are $count recoverable records. Restore all? Existing files will never be overwritten.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(_label('Cancelar', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(_label('Restaurar todo', 'Restore all'))),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final restored = await _store.restoreCleanupTrash();
      final remaining = await _store.cleanupTrashCount();
      if (!mounted) return;
      _showMessage(_label('Restaurados: $restored · Pendientes: $remaining', 'Restored: $restored · Remaining: $remaining'));
      await _reload();
    } catch (error) {
      if (mounted) _showMessage(_label('No se pudo restaurar: $error', 'Restore failed: $error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addFolder() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final path = await getDirectoryPath();
      if (path == null || path.isEmpty) return;
      await _store.addFolder(path);
      await _reload();
    } catch (error) {
      if (!mounted) return;
      _showMessage(AppLocalizations.of(context).errorOpenNzb('$error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openAccountSettings() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const AccountScreen(),
    ));
  }

  Future<void> _openCloudSettings() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const CloudLibrarySettings(),
    ));
    if (mounted) await _reload();
  }

  Future<void> _clearCloudMirrors() async {
    if (_busy || _loading || _refreshing) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_label('Eliminar copias locales', 'Remove local copies')),
        content: Text(_label(
          'Se eliminarán del iPhone los NZB y manifiestos idénticos al catálogo Cloud actualizado. Los archivos sin coincidencia y los vinculados al historial se conservarán. No se modifica Cloudflare ni el ordenador. Mantén tu respaldo original.',
          'Delete iPhone NZBs and manifests identical to the refreshed Cloud catalog. Unmatched and history-linked files are kept. Cloudflare and your computer are unchanged. Keep your original backup.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_label('Cancelar', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_label('Eliminar copias', 'Remove copies'))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final history = await PlaybackHistoryStore().load();
      final watched = await WatchedEpisodeStore().load();
      final result = await _store.clearCloudMirrors(protectedPaths: {
        for (final e in history) e.nzbPath,
        for (final e in watched) e.nzbPath,
      });
      if (mounted) _showMessage(_label(
        '${result.removed} copias eliminadas · ${result.retained} conservadas · ${result.failed} errores',
        '${result.removed} copies removed · ${result.retained} kept · ${result.failed} errors'));
    } catch (error) {
      if (mounted) _showMessage(_label(
        'No se pudo completar la limpieza: $error',
        'Cleanup could not complete: $error'));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _reload();
      }
    }
  }

  Future<void> _refreshLibrary({bool refreshAddon = true}) async {
    if (_busy || _refreshing) return;
    final addon = _addons;
    if (refreshAddon && addon != null) unawaited(addon.syncCatalogs());
    if (_store.directory != null) {
      await _reload();
      return;
    }
    setState(() => _busy = true);
    try {
      final count = await CloudLibrary.shared.refresh();
      if (count != null && mounted) {
        _showMessage(_label('Biblioteca Cloud: $count archivos', 'Cloud library: $count files'));
      }
    } catch (_) {
      if (mounted) _showMessage(_label(
        'No se pudo actualizar Cloud. Se conserva el último catálogo.',
        'Cloud refresh failed. Keeping the last catalog.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _reload();
  }

  Future<void> _play(LocalLibraryItem item) => widget.onPlay(item.nzbPath);

  /// Uzun basma menüsü. Öğe ya da klasörü kitaplıktan kalktıysa true.
  Future<bool> _confirmRemove(LocalLibraryItem item) async {
    if (!item.imported) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_label('Eliminar esta versión', 'Delete this version')),
        content: Text(_label(
          'Solo se eliminará este NZB importado y su manifiesto. Las demás versiones se conservarán.',
          'Only this imported NZB and its manifest will be removed. Other versions are kept.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_label('Cancelar', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_label('Eliminar', 'Delete'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return false;
    try {
      await _store.remove(item);
      await _reload();
      return true;
    } catch (error) {
      if (mounted) _showMessage(_label('No se pudo eliminar: $error', 'Delete failed: $error'));
      return false;
    }
  }

  Future<bool> _showActions(LocalLibraryItem item) async {
    final l10n = AppLocalizations.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.play_arrow_rounded),
              title: Text(l10n.play),
              onTap: () => Navigator.of(sheetContext).pop('play'),
            ),
            if (item.imported)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: Text(l10n.libraryRemove),
                onTap: () => Navigator.of(sheetContext).pop('remove'),
              ),
            if (item.folder != null)
              ListTile(
                leading: const Icon(Icons.folder_off_outlined),
                title: Text(l10n.libraryRemoveFolder),
                onTap: () => Navigator.of(sheetContext).pop('folder'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return false;
    switch (action) {
      case 'play':
        await _play(item);
        return false;
      case 'remove':
        return _confirmRemove(item);
      case 'folder':
        await _store.removeFolder(item.folder!);
        await _reload();
        return true;
    }
    return false;
  }

  String _movieGroupKey(LocalLibraryItem item) {
    final id = item.tmdbId ?? int.tryParse(_resolved[_movieKey(item)]?.tmdbId ?? '');
    // Never merge uncertain matches by title alone.
    return id == null || id <= 0 ? _movieKey(item) : 'tmdb:$id';
  }

  Map<String, List<LocalLibraryItem>> _movieGroups() {
    final key = (_movies, _resolvedVersion);
    final cached = _groupsCache;
    if (cached != null && _groupsCacheKey == key) return cached;
    _groupsCacheKey = key;
    return _groupsCache = _computeMovieGroups();
  }

  Map<String, List<LocalLibraryItem>> _computeMovieGroups() {
    final groups = <String, List<LocalLibraryItem>>{};
    for (final item in _movies) {
      groups.putIfAbsent(_movieGroupKey(item), () => []).add(item);
    }
    return groups;
  }

  Future<void> _openMovie(LocalLibraryItem item, List<LocalLibraryItem> versions) async {
    final metadata = _movieMeta(item);
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => _MovieDetailsScreen(
        item: item,
        metadata: metadata,
        versions: versions,
        onPlay: _play,
        onAutoPlay: _addons == null ? null : (ctx, data, selected) =>
            _playBestSource(ctx, _movieAddon(item, data), selected, _play),
        addonAction: _addons == null ? null : (ctx, data) {
          final title = _movieAddon(item, data);
          return title == null ? null : () => _openAddon(ctx, title);
        },
        onRemove: _confirmRemove,
        favorite: _isMovieFavorite(item),
        onFavorite: () => _toggleFavorite(_movieFavorite(item),
            oldKey: 'favorite:${_movieKey(item)}'),
      ),
    ));
  }

  Future<void> _openSeries(LocalSeries series) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _SeriesScreen(
          series: series,
          metadata: _seriesMeta(series),
          onPlay: _play,
          onAutoPlay: _addons == null ? null : (ctx, selected, playLocal) =>
              _playBestSource(ctx, _seriesAddon(series), selected, playLocal),
          addonAction: _addons == null ? null : (ctx, data) {
            final title = _seriesAddon(series, data);
            return title == null ? null : () => _openAddon(ctx, title);
          },
          onActions: _showActions,
          favorite: _isSeriesFavorite(series),
          onFavorite: () => _toggleSeriesFavorite(series),
        ),
      ),
    );
  }

  final _discoveryMemo = CatalogProjection<List<DiscoveryEntry>>();
  List<DiscoveryEntry> _discoveryEntries() => _discoveryMemo.get(
      (_movies, _series, _resolvedVersion, _addonRevision), () {
    final entries = <DiscoveryEntry>[];
    for (final versions in _movieGroups().values) {
      final item = versions.first;
      final data = _resolved[_movieKey(item)];
      final id = item.tmdbId ?? int.tryParse(data?.tmdbId ?? '');
      if (id == null || id <= 0) continue;
      entries.add(DiscoveryEntry(id: id, title: data?.title ?? item.title,
        metadata: data, year: data?.year ?? item.year,
        open: () => _openMovie(item, versions)));
    }
    for (final series in _seriesGroups()) {
      final data = _resolved[_seriesKey(series)];
      final id = series.tmdbId ?? int.tryParse(data?.tmdbId ?? '');
      if (id == null || id <= 0) continue;
      entries.add(DiscoveryEntry(id: -id, title: data?.title ?? _seriesTitle(series),
        metadata: data, year: data?.year, open: () => _openSeries(series)));
    }
    final known = entries.map((entry) => entry.id).toSet();
    for (final title in [..._addonOnly('movie'), ..._addonOnly('series')]) {
      final data = _addonData(title);
      final id = int.tryParse(data.tmdbId ?? '');
      if (id == null || id <= 0) continue;
      final key = title.type == 'movie' ? id : -id;
      if (!known.add(key)) continue;
      entries.add(DiscoveryEntry(id: key, title: data.title ?? title.name,
          metadata: data, year: data.year, open: () => _openAddon(context, title)));
    }
    return entries;
  });

  Future<void> _openSagaDiscovery([int tab = 0]) async {
    final entries = _discoveryEntries();
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SagaDiscoveryScreen(entries: entries,
        initialTab: tab, spanish: _spanish, indexing: _indexing || _addonIndexing,
        includeVerifiedCollections: _addons?.manifest != null),
    ));
  }

  Future<void> _openNewArrivals() async {
    final movies = _movieGroups().values.where((versions) =>
        versions.any((e) => (_arrivals[e.nzbPath] ?? 0) > 0)).toList()
      ..sort((a, b) => _lastArrival(b).compareTo(_lastArrival(a)));
    final series = _seriesGroups().where((series) =>
        series.episodes.any((e) => (_arrivals[e.nzbPath] ?? 0) > 0)).toList()
      ..sort((a, b) => _lastArrival(b.episodes).compareTo(_lastArrival(a.episodes)));
    final rows = <Widget Function(BuildContext)>[
      if (movies.isEmpty && series.isEmpty)
        (_) => Text(_label('Los nuevos archivos aparecerán aquí tras sincronizar la biblioteca. El seguimiento comienza con esta actualización.',
            'New files will appear here after library synchronization. Tracking starts with this update.')),
      if (movies.isNotEmpty)
        (ctx) => Text(_label('Películas añadidas', 'New movies'), style: Theme.of(ctx).textTheme.titleLarge),
      for (final versions in movies)
        (_) => NewArrivalTile(
          key: ValueKey(_movieKey(versions.first)),
          metadata: _movieMeta(versions.first),
          initialMetadata: _resolved[_movieKey(versions.first)],
          title: versions.first.title,
          subtitle: _arrivalDate(_lastArrival(versions)),
          icon: Icons.movie_outlined,
          onTap: () => _openMovie(versions.first, versions)),
      if (series.isNotEmpty)
        (ctx) => Text(_label('Nuevos capítulos', 'New episodes'), style: Theme.of(ctx).textTheme.titleLarge),
      for (final item in series)
        (_) => NewArrivalTile(
          key: ValueKey(_seriesKey(item)),
          metadata: _seriesMeta(item),
          initialMetadata: _resolved[_seriesKey(item)],
          title: _seriesTitle(item),
          subtitle: '${item.episodes.where((e) => (_arrivals[e.nzbPath] ?? 0) > 0).map((e) => (e.season, e.episode)).toSet().length} '
              '${_label("capítulos", "episodes")} · ${_arrivalDate(_lastArrival(item.episodes))}',
          icon: Icons.tv_rounded,
          onTap: () => _openSeries(item)),
    ];
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) => Scaffold(
      appBar: AppBar(title: Text(_label('Novedades', 'New arrivals'))),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: rows.length,
        itemBuilder: (ctx, index) => rows[index](ctx)),
    )));
  }

  int _lastArrival(List<LocalLibraryItem> items) =>
      items.fold<int>(0, (a, e) => a > (_arrivals[e.nzbPath] ?? 0) ? a : (_arrivals[e.nzbPath] ?? 0));

  String _arrivalDate(int timestamp) =>
      MaterialLocalizations.of(context).formatCompactDate(DateTime.fromMillisecondsSinceEpoch(timestamp));

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final canImport = PlayerLauncher.supportsFileSelection && !_store.cloudOnly;
    final hasItems = _movies.isNotEmpty || _series.isNotEmpty ||
        _knownAddons('movie').isNotEmpty || _knownAddons('series').isNotEmpty;
    final hasAddon = _addons?.manifest != null && _destination == 0;

    final showTabs =
        (!_loading || _knownMovies.isNotEmpty || _knownSeries.isNotEmpty) && (hasItems || hasAddon) && _destination != 1 && _destination != _home;
    if (widget.managementOnly) {
      return Scaffold(
        appBar: AppBar(title: Text(_label('Gestionar biblioteca', 'Manage library'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (_loading || _busy) const LinearProgressIndicator(),
          if (canImport) ListTile(
            leading: const Icon(Icons.file_download_outlined),
            title: Text(l10n.libraryImport),
            onTap: _busy || _loading ? null : _import,
          ),
          if (canImport && _canAddFolder) ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: Text(l10n.libraryAddFolder),
            onTap: _busy || _loading ? null : _addFolder,
          ),

          ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(_label('Cuenta Marea', 'Marea account')),
            onTap: _busy || _loading ? null : _openAccountSettings,
          ),
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: Text(_label('Biblioteca Cloud', 'Cloud library')),
            subtitle: Text(_label('Conectar almacenamiento privado R2', 'Connect private R2 storage')),
            onTap: _busy || _loading ? null : _openCloudSettings,
          ),
          ListTile(
            leading: const Icon(Icons.refresh_rounded),
            title: Text(_store.cloudOnly ? _label('Sincronizar biblioteca Cloud', 'Sync cloud library') : _label('Actualizar biblioteca', 'Refresh library')),
            onTap: _busy || _loading || _refreshing ? null : _refreshLibrary,
          ),
          if (_store.cloudOnly && !_store.isNativeTv) ListTile(
            leading: const Icon(Icons.delete_sweep_outlined),
            title: Text(_label('Eliminar copias locales', 'Remove local copies')),
            subtitle: Text(_label('Solo copias idénticas registradas en Cloud; conserva historial y archivos no verificados.', 'Only identical copies listed in Cloud; keeps history and unverified files.')),
            onTap: _busy || _loading || _refreshing ? null : _clearCloudMirrors,
          ),
          if (SendToTv.enabled) ListTile(
            leading: const Icon(Icons.connected_tv_rounded),
            title: Text(_label('Configurar Marea TV', 'Set up Marea TV')),
            subtitle: Text(_label('Copia tu configuración mediante un código seguro.',
              'Copy your settings with a secure code.')),
            onTap: _busy || _loading ? null : () => unawaited(showConfigureMareaTv(context)),
          ),
          if (!_store.cloudOnly && SendToTv.enabled) ListTile(
            leading: const Icon(Icons.connected_tv_rounded),
            title: Text(_label('Copiar biblioteca a la tele', 'Copy library to the TV')),
            subtitle: Text(_label(
              'Pasa tus NZB a Marea TV para verlos allí sin el teléfono. Solo se envía lo nuevo.',
              'Copies your NZBs to Marea TV so it plays them without the phone. Only new titles are sent.')),
            onTap: _busy || _loading ? null : () => unawaited(showCopyLibraryToTv(
              context,
              nzbPaths: () async => [for (final item in await _store.scan()) if (!CloudLibrary.isCloudPath(item.nzbPath)) item.nzbPath],
            )),
          ),
          if (!_store.cloudOnly) ListTile(
            leading: const Icon(Icons.cleaning_services_outlined),
            title: Text(_label('Limpieza inteligente', 'Smart cleanup')),
            subtitle: Text(_label('Analiza toda la biblioteca: copias verificadas y probables.', 'Scan the entire library for verified and probable copies.')),
            onTap: _busy || _loading ? null : _cleanDuplicates,
          ),
          if (!_store.cloudOnly) ListTile(
            leading: const Icon(Icons.restore_from_trash_outlined),
            title: Text(_label('Papelera de limpieza', 'Cleanup trash')),
            subtitle: Text(_label('Recuperar todas las copias retiradas.', 'Recover all removed copies.')),
            onTap: _busy || _loading ? null : _restoreCleanupTrash,
          ),
          Text(_label('${_movieGroups().length} películas · ${_seriesGroups().length} series',
            '${_movieGroups().length} movies · ${_seriesGroups().length} series')),
        ]),
      );
    }
    if (widget.televisionHome) return _buildTvShell(context, l10n, hasItems);
    return DefaultTabController(
      length: 2,
      // İçerik yalnızca dizilerse doğrudan Diziler sekmesi açılsın.
      initialIndex: _movies.isEmpty && _series.isNotEmpty ? 1 : _catalogTab,
      key: ValueKey((_movies.isEmpty && _series.isNotEmpty, _catalogTabRequest)),
      child: _withAmbient(context, Scaffold(
        // Bajamar: the ambient tint shows through; content scrolls under the
        // glass dock on the home only.
        backgroundColor: widget.catalogHome || MareaTv.enabled ? Colors.transparent : null,
        extendBody: widget.catalogHome,
        appBar: AppBar(
          forceMaterialTransparency: widget.catalogHome && _destination == _home,
          title: widget.catalogHome && _destination == _home
              ? const MareaLockup()
              : Text(widget.catalogHome
                  ? switch (_destination) {
                      0 => _label('Catálogo', 'Catalog'),
                      1 => _label('Seguir viendo', 'Continue watching'),
                      _ => _label('Mi lista', 'My list'),
                    }
                  : _tvCatalog && _destination == 2
                      ? _label('Mi lista', 'My list')
                      : _store.isNativeTv ? _label('Biblioteca Cloud', 'Cloud library') : l10n.libraryCardTitle),
          actions: [
            if (widget.onProfiles != null && widget.catalogHome && _destination == _home)
              IconButton(tooltip: _label('Cambiar de perfil', 'Switch profile'),
                icon: const Icon(Icons.account_circle_outlined),
                onPressed: _busy || _loading ? null : widget.onProfiles),
            if (_tvCatalog && !widget.catalogHome)
              TextButton.icon(
                onPressed: _loading ? null : () => _selectDestination(_destination == 2 ? 0 : 2),
                icon: Icon(_destination == 2 ? Icons.video_library_outlined : Icons.favorite_border),
                label: Text(_destination == 2 ? _label('Catálogo', 'Catalog') : _label('Mi lista', 'My list')),
              ),
            if (hasItems && _destination != 1)
              IconButton(tooltip: _label('Novedades', 'New arrivals'), icon: const Icon(Icons.new_releases_outlined), onPressed: _openNewArrivals),
            if (!widget.catalogHome) ...[
            if (_store.isNativeTv) IconButton(
              tooltip: _label('Cuenta Marea', 'Marea account'),
              icon: const Icon(Icons.account_circle_outlined),
              onPressed: _busy || _loading ? null : _openAccountSettings,
            ),
            if (_store.isNativeTv) IconButton(
              tooltip: _label('Biblioteca Cloud', 'Cloud library'),
              icon: const Icon(Icons.cloud_outlined),
              onPressed: _busy || _loading ? null : _openCloudSettings,
            ),
            if (canImport && _canAddFolder)
              IconButton(
                tooltip: l10n.libraryAddFolder,
                icon: const Icon(Icons.create_new_folder_outlined),
                onPressed: _busy ? null : _addFolder,
              ),
            if (canImport)
              IconButton(
                tooltip: l10n.libraryImport,
                icon: const Icon(Icons.file_download_outlined),
                onPressed: _busy ? null : _import,
              ),
            if (!_store.cloudOnly) IconButton(
              tooltip: _label('Limpieza inteligente', 'Smart cleanup'),
              icon: const Icon(Icons.cleaning_services_outlined),
              onPressed: _busy || _loading ? null : _cleanDuplicates,
            ),
            ],
            if (widget.catalogHome && _destination != 1)
              IconButton(
                tooltip: _label('Ajustes', 'Settings'),
                icon: const Icon(Icons.settings_outlined),
                onPressed: _busy || _loading ? null : _openSettings,
              ),
            if (!widget.catalogHome || _destination != 1)
            IconButton(
              tooltip: l10n.libraryRefresh,
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loading || _busy || _refreshing ? null : _refreshLibrary,
            ),
          ],
          bottom: showTabs
              ? TabBar(
                  tabs: [
                    if (hasAddon) Tab(text: l10n.libraryMovies) else Tab(text: '${l10n.libraryMovies} (${_tvCatalog && _destination == 2 ? _movieGroups().values.where((versions) => versions.any(_isMovieFavorite)).length : _movieGroups().length})'),
                    if (hasAddon) Tab(text: l10n.librarySeries) else Tab(text: '${l10n.librarySeries} (${_tvCatalog && _destination == 2 ? _seriesGroups().where(_isSeriesFavorite).length : _seriesGroups().length})'),
                  ],
                )
              : null,
        ),
        body: _tvCatalog && !widget.catalogHome
            ? Builder(builder: (context) => _buildBody(context, l10n, canImport))
            : AnimatedSwitcher(
          duration: MareaMotion.duration,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: KeyedSubtree(
            key: ValueKey(_destination),
            child: Builder(builder: (context) {
              final home = widget.catalogHome && _destination == _home && hasItems;
              final Widget child = widget.catalogHome && _destination == 1
                  ? widget.historyContent ?? const SizedBox.shrink()
                  : home
                      ? _buildHome(context, l10n)
                      : _buildBody(context, l10n, canImport && !widget.catalogHome);
              if (home || !widget.catalogHome) return child;
              // Other destinations still end above the floating dock.
              final inset = MediaQuery.paddingOf(context).bottom;
              return Padding(
                padding: EdgeInsets.only(bottom: inset),
                child: MediaQuery.removePadding(
                    context: context, removeBottom: true, child: child),
              );
            }),
          ),
        ),
        bottomNavigationBar: widget.catalogHome
            ? _MareaDock(
                selected: _destination,
                labels: (
                  home: _label('Inicio', 'Home'),
                  catalog: _label('Catálogo', 'Catalog'),
                  continueWatching: _label('Seguir viendo', 'Continue watching'),
                  favorites: _label('Mi lista', 'My list'),
                  settings: _label('Ajustes', 'Settings'),
                ),
                onSelect: _selectDestination,
              )
            : null,
      )),
    );
  }

  Widget _buildTvShell(BuildContext context, AppLocalizations l10n, bool hasItems) {
    final home = _destination == _home;
    void goHome() {
      _selectDestination(_home);
      _tvHomeFocus.requestFocus();
    }
    bool backToHome() {
      if (_destination == _home) return false;
      goHome();
      return true;
    }
    final navItems = <(int, String, VoidCallback, bool)>[
      (0, _label('Inicio', 'Home'), goHome, home),
      (1, _label('Películas', 'Movies'), () => _seeAll(0), _destination == 0 && _catalogTab == 0),
      (2, _label('Series', 'Series'), () => _seeAll(1), _destination == 0 && _catalogTab == 1),
      (3, _label('Mi lista', 'My list'), () => _selectDestination(2), _destination == 2),
      (4, _label('Seguir viendo', 'Continue watching'), () => _selectDestination(1), _destination == 1),
      (5, _label('Sagas', 'Sagas'), () => _openSagaDiscovery(), false),
      if (hasItems || _addons?.manifest != null) (6, _label('Buscar', 'Search'), () {
        if (_destination != 0 && _destination != 2) _seeAll(0);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_openTvSearch());
        });
      }, false),
      if (widget.onProfiles != null) (7, _label('Perfil', 'Profile'), widget.onProfiles!, false),
      (8, _label('Ajustes', 'Settings'), () => unawaited(_openSettings()), false),
    ];
    void focusNav(int index) {
      final node = _tvNavNodes[navItems[index].$1];
      node.requestFocus();
      final target = node.context;
      if (target != null) {
        unawaited(Scrollable.ensureVisible(target, alignment: 0.5,
          duration: const Duration(milliseconds: 100)));
      }
    }
    Widget nav(int index) {
      final (id, label, action, selected) = navItems[index];
      final node = _tvNavNodes[id];
      return Focus(
        key: ValueKey(id),
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
            return KeyEventResult.ignored;
          }
          final key = event.logicalKey;
          if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight) {
            final next = index + (key == LogicalKeyboardKey.arrowLeft ? -1 : 1);
            if (next >= 0 && next < navItems.length) focusNav(next);
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.arrowDown) {
            if (_destination == 0 || _destination == 2) {
              if (_tvSearchFocus.context != null) _tvSearchFocus.requestFocus();
            } else {
              final candidates = _tvContentFocus.traversalDescendants;
              if (candidates.isNotEmpty) candidates.first.requestFocus();
            }
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: TextButton(
          autofocus: id == 0,
          focusNode: node,
          style: TextButton.styleFrom(
            foregroundColor: selected ? MareaColors.coral : Colors.white,
            backgroundColor: Colors.transparent,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ).copyWith(
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.focused) ? const Color(0xFF202C37) : Colors.transparent),
            side: WidgetStateProperty.resolveWith((states) => BorderSide(
              color: states.contains(WidgetState.focused) ? MareaColors.coral : Colors.transparent,
              width: 2,
            )),
          ),
          onPressed: () { node.requestFocus(); action(); },
          child: Text(label),
        ),
      );
    }
    return HolidayOverlay(child: TvRootBackScope(
      onBack: backToHome,
      onRecoverFocus: () {
        final selected = navItems.indexWhere((item) => item.$4);
        focusNav(selected < 0 ? 0 : selected);
      },
      child: PopScope(
      canPop: home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) backToHome();
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent && isTvBackKey(event.logicalKey) && backToHome()) {
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Scaffold(
        backgroundColor: const Color(0xFF0D1217),
        body: SafeArea(child: Column(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            color: const Color(0xFF101820),
            child: Row(children: [
              const MareaLockup(),
              const SizedBox(width: 24),
              Expanded(child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (var i = 0; i < navItems.length; i++) nav(i),
                ]),
              )),
            ]),
          ),
          if (_refreshing) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: Focus(
            focusNode: _tvContentFocus,
            child: home
            ? hasItems ? _buildHome(context, l10n) : _buildBody(context, l10n, false)
            : _destination == 1
              ? widget.historyContent ?? const SizedBox.shrink()
              : DefaultTabController(
                  length: 2,
                  initialIndex: _catalogTab,
                  key: ValueKey((_destination, _catalogTabRequest)),
                  child: Builder(builder: (context) => Column(children: [
                    if (_destination == 2) TabBar(tabs: [
                      Tab(text: _label('Películas', 'Movies')),
                      Tab(text: _label('Series', 'Series')),
                    ]),
                    Expanded(child: _buildBody(context, l10n, false)),
                  ])),
                )),
          ),
        ])),
      )),
    )));
  }

  /// Home tint behind the whole catalog scaffold; flat page colour on the
  /// other destinations.
  Widget _withAmbient(BuildContext context, Widget scaffold) {
    scaffold = HolidayOverlay(child: scaffold);
    // TV library: the deep Marea glow behind the shelves.
    if (!widget.catalogHome && MareaTv.enabled) {
      return MareaAmbient(
        tint: MareaColors.deepGlow,
        center: const Alignment(-0.6, -1),
        child: scaffold,
      );
    }
    if (!widget.catalogHome) return scaffold;
    return ValueListenableBuilder<Color?>(
      valueListenable: _homeTint,
      builder: (context, tint, child) => MareaAmbient(
        tint: _destination == _home && tint != null
            ? tint
            : Theme.of(context).scaffoldBackgroundColor,
        child: child,
      ),
      child: scaffold,
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppLocalizations l10n,
    bool canImport,
  ) {
    final theme = Theme.of(context);
    if (_loading && _knownMovies.isEmpty && _knownSeries.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_destination == 0 && _addons?.manifest != null) {
      return _buildUnifiedCatalog(context, l10n);
    }
    if (_movies.isEmpty && _series.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.video_library_outlined,
                size: 56,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                l10n.libraryEmpty,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _store.cloudOnly ? _label('Conecta Cloud y sincroniza tu biblioteca en Ajustes.', 'Connect Cloud and sync your library in Settings.') : l10n.libraryEmptyHint,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (canImport) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _busy ? null : _import,
                  icon: const Icon(Icons.file_download_outlined),
                  label: Text(l10n.libraryImport),
                ),
              ],
            ],
          ),
        ),
      );
    }
    final view = _view();
    final groups = view.groups;
    final movies = view.movies;
    final seriesItems = view.series;
    final emptyText = _filtering
        ? _label('Ningún título coincide con los filtros.', 'No titles match the filters.')
        : _query.trim().isEmpty
        ? (_destination == 2 ? _label('No hay favoritos todavía.', 'No favorites yet.') : l10n.libraryTabEmpty)
        : _label('No se encontraron resultados', 'No results found');
    return Column(
      children: [
        _libraryControls(context, movies.length, seriesItems.length, view.movieTotal, view.seriesTotal),
        if (!_postersAvailable)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.libraryPostersHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: TabBarView(
            physics: widget.televisionHome ? const NeverScrollableScrollPhysics() : null,
            children: [
              _grid(
                count: movies.length,
                controller: _tvCatalog ? _tvMovieScroll : null,
                emptyText: emptyText,
                builder: (index) {
                  final item = movies[index];
                  final versions = groups[_movieGroupKey(item)]!;
                  return _PosterTile(
                    key: ValueKey(_movieKey(item)),
                    focusNode: _tvCatalog && index == 0 ? _tvMovieFirst : null,
                    metadata: _movieMeta(item),
                    fallbackTitle: item.title,
                    subtitle: versions.length > 1
                        ? _qualityCount(context, versions)
                        : (_resolved[_movieKey(item)]?.year ?? item.year)?.toString(),
                    icon: Icons.movie_outlined,
                    onTap: () => _openMovie(item, versions),
                    onLongPress: versions.length == 1 ? () => _showActions(item) : null,
                  );
                },
              ),
              _grid(
                count: seriesItems.length,
                controller: _tvCatalog ? _tvSeriesScroll : null,
                emptyText: emptyText,
                builder: (index) {
                  final series = seriesItems[index];
                  return _PosterTile(
                    key: ValueKey(_seriesKey(series)),
                    focusNode: _tvCatalog && index == 0 ? _tvSeriesFirst : null,
                    metadata: _seriesMeta(series),
                    fallbackTitle: series.title.isNotEmpty
                        ? series.title
                        : 'TMDB ${series.tmdbId ?? ''}',
                    subtitle: _seriesSubtitle(series),
                    icon: Icons.tv_rounded,
                    onTap: () => _openSeries(series),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }


  Future<void> _searchAddons(String value) async {
    final session = _addons;
    if (session == null || value.trim().isEmpty || !mounted) return;
    await session.searchCatalogs(value);
  }

  final _unifiedRowsMemo = CatalogProjection<({List<({String name, int? year, double? rating, Widget Function(FocusNode?) tile})> movies, List<({String name, int? year, double? rating, Widget Function(FocusNode?) tile})> series})>();

  Widget _buildUnifiedCatalog(BuildContext context, AppLocalizations l10n) {
    final session = _addons!;
    final view = _view();
    final movies = view.movies;
    final series = view.series;
    final movieOnly = _addonOnly('movie');
    final seriesOnly = _addonOnly('series');

    bool visible(AddonTitle title) {
      if (_resolutionFilter != null || _hdrFilter) return false;
      if (_genreFilter != null && !_addonData(title).genres.contains(_genreFilter)) return false;
      final year = _addonData(title).year;
      if (_decadeFilter != null && (year == null || year ~/ 10 * 10 != _decadeFilter)) {
        return false;
      }
      return _normalizeTitle(_addonData(title).title ?? title.name).contains(_normalizeTitle(_query));
    }

    final projection = _unifiedRowsMemo.get((_viewCacheKey, _addonRevision, _language), () {
    final movieRows = <({String name, int? year, double? rating, Widget Function(FocusNode?) tile})>[];
    final seriesRows = <({String name, int? year, double? rating, Widget Function(FocusNode?) tile})>[];
    for (final item in movies) {
      final versions = view.groups[_movieGroupKey(item)]!;
      final data = _resolved[_movieKey(item)];
      movieRows.add((name: data?.title ?? item.title, year: data?.year ?? item.year,
        rating: data?.tmdbRating, tile: (focusNode) => _PosterTile(
          focusNode: focusNode,
          key: ValueKey(_movieKey(item)), metadata: _movieMeta(item),
          fallbackTitle: item.title,
          subtitle: versions.length > 1 ? _qualityCount(this.context, versions) : (data?.year ?? item.year)?.toString(),
          icon: Icons.movie_outlined, onTap: () => _openMovie(item, versions),
          onLongPress: versions.length == 1 ? () => _showActions(item) : null,
        )));
    }
    for (final item in series) {
      final data = _resolved[_seriesKey(item)];
      seriesRows.add((name: data?.title ?? _seriesTitle(item), year: data?.year,
        rating: data?.tmdbRating, tile: (focusNode) => _PosterTile(
          focusNode: focusNode,
          key: ValueKey(_seriesKey(item)), metadata: _seriesMeta(item),
          fallbackTitle: _seriesTitle(item),
          subtitle: _seriesSubtitle(item),
          icon: Icons.tv_rounded, onTap: () => _openSeries(item),
        )));
    }

    for (final title in [...movieOnly, ...seriesOnly].where(visible)) {
      final data = _addonData(title);
      final row = (name: data.title ?? title.name, year: data.year,
        rating: data.tmdbRating, tile: (FocusNode? focusNode) => _addonTile(this.context, title, focusNode: focusNode));
      (title.type == 'movie' ? movieRows : seriesRows).add(row);
    }
    int compare(({String name, int? year, double? rating, Widget Function(FocusNode?) tile}) a,
        ({String name, int? year, double? rating, Widget Function(FocusNode?) tile}) b) {
      final name = _normalizeTitle(a.name).compareTo(_normalizeTitle(b.name));
      final value = switch (_sort) {
        _LibrarySort.nameAsc => name,
        _LibrarySort.nameDesc => -name,
        _LibrarySort.yearDesc => (b.year ?? -1).compareTo(a.year ?? -1),
        _LibrarySort.yearAsc => (a.year ?? 9999).compareTo(b.year ?? 9999),
        _LibrarySort.rating => (b.rating ?? -1).compareTo(a.rating ?? -1),
      };
      return value == 0 ? name : value;
    }
    movieRows.sort(compare);
    seriesRows.sort(compare);
    return (movies: movieRows, series: seriesRows);
    });
    final movieRows = projection.movies;
    final seriesRows = projection.series;

    Widget tab(String type, List<({String name, int? year, double? rating, Widget Function(FocusNode?) tile})> rows) {
      final catalog = session.selected[type];
      final busy = session.busy.isNotEmpty || session.syncing || session.searching;
      final submittedQuery = session.searches[type] ?? '';
      final searchMore = submittedQuery.isNotEmpty &&
          submittedQuery == _query.trim() && session.next[type] != null;
      final searchAction = searchMore || (_query.trim().isNotEmpty && session.canSearch(type));
      final error = session.errors[type];
      final canRetry = error != null && (!session.isCapped(type) || searchAction);
      return Column(children: [
        if (busy) ...[
          const LinearProgressIndicator(minHeight: 2),
          Padding(padding: const EdgeInsets.all(6), child: Text(session.searching
              ? _label('Buscando en el catálogo…', 'Searching the catalog…')
              : _label('Sincronizando · ${rows.length} títulos disponibles',
                  'Syncing · ${rows.length} titles available'))),
        ],
        if (session.cacheWarning != null) Padding(padding: const EdgeInsets.all(6),
          child: Text(session.cacheWarning!, style: Theme.of(context).textTheme.bodySmall)),
        if (error != null) Padding(padding: const EdgeInsets.all(8),
          child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        Expanded(child: _grid(count: rows.length, emptyText: l10n.libraryTabEmpty,
          controller: _tvCatalog ? (type == 'series' ? _tvSeriesScroll : _tvMovieScroll) : null,
          builder: (index) => rows[index].tile(_tvCatalog && index == 0
            ? (type == 'series' ? _tvSeriesFirst : _tvMovieFirst) : null))),

        // Browseable catalogs continue automatically. Keep an explicit retry
        // for failures and page continuation only for an intentional search.
        if (catalog != null && (canRetry || searchMore))
          Padding(padding: const EdgeInsets.only(bottom: 12),
            child: TextButton(
              onPressed: (searchAction ? session.searching : busy) ? null : () {
                final query = _query.trim();
                if (searchMore) {
                  unawaited(session.load(type, append: true));
                } else if (query.isNotEmpty && session.canSearch(type)) {
                  unawaited(session.load(type, search: query));
                } else if (!catalog.searchRequired) {
                  unawaited(session.syncCatalogs(refresh: true));
                }
              },
              child: Text(searchMore ? _label('Más resultados de búsqueda', 'More search results') :
                  _label('Reintentar sincronización', 'Retry sync')),
            )),
      ]);
    }

    return Column(children: [
      _libraryControls(context, movieRows.length, seriesRows.length,
          view.movieTotal + movieOnly.length, view.seriesTotal + seriesOnly.length),
      Expanded(child: TabBarView(
        physics: widget.televisionHome ? const NeverScrollableScrollPhysics() : null,
        children: [
        tab('movie', movieRows), tab('series', seriesRows),
      ])),
    ]);
  }

  void _selectDestination(int index) {
    if (index == 3) {
      if (!_busy && !_loading) unawaited(_openSettings());
      return;
    }
    if (_destination == index) return;
    _searchController.clear();
    setState(() {
      _destination = index;
      _query = '';
      if (_tvCatalog) {
        _clearFilters();
        if (index == 2) {
          final hasFavoriteMovies = _movieGroups().values.any(
            (versions) => versions.any(_isMovieFavorite),
          );
          if (!hasFavoriteMovies && _seriesGroups().any(_isSeriesFavorite)) {
            _catalogTab = 1;
            _catalogTabRequest++;
          }
        }
      }
    });
    if (index == 0) unawaited(_loadAddonInitial());
  }

  void _seeAll(int tab) {
    _searchController.clear();
    setState(() {
      _destination = 0;
      _query = '';
      _catalogTab = tab;
      if (widget.televisionHome) _clearFilters();
      _catalogTabRequest++;
    });
    unawaited(_loadAddonInitial());
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour >= 6 && hour < 13) return _label('Buenos días.', 'Good morning.');
    if (hour >= 13 && hour < 21) return _label('Buenas tardes.', 'Good afternoon.');
    return _label('Buenas noches.', 'Good evening.');
  }

  /// Marea home ("Tu corriente de hoy"): greeting, continue watching, then
  /// poster rails. Only real library data; no invented sections.
  final _homeMovieMemo = CatalogProjection<List<LocalLibraryItem>>();
  final _homeSeriesMemo = CatalogProjection<List<LocalSeries>>();
  final _homeFavoriteMemo = CatalogProjection<({List<LocalLibraryItem> movies, List<LocalSeries> series})>();
  final _spotlightMemo = CatalogProjection<List<_SpotlightEntry>>();
  final _homeCardMemo = CatalogProjection<({List<({String name, Widget Function() tile})> movies, List<({String name, Widget Function() tile})> series})>();
  final _homeArrivalMemo = CatalogProjection<({List<LocalLibraryItem> movies, List<LocalSeries> series})>();

  Future<MediaMetadata?> _addonSpotlightMetadata(AddonTitle title) {
    _requestAddonMetadata(title);
    return Future.value(_addonData(title));
  }

  Widget _buildHome(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final groups = _movieGroups();
    final movies = _homeMovieMemo.get((groups, _resolvedVersion, _sort), () =>
        groups.values.map((versions) => versions.first).toList()
        ..sort((a, b) => _compare(_movieKey(a), a.title, a.year,
            _movieKey(b), b.title, b.year)));
    final series = _homeSeriesMemo.get((_seriesGroups(), _resolvedVersion, _sort), () =>
        List<LocalSeries>.of(_seriesGroups())
        ..sort((a, b) => _compare(_seriesKey(a), _seriesTitle(a), null,
            _seriesKey(b), _seriesTitle(b), null)));
    final extraMovies = _addonOnly('movie');
    final extraSeries = _addonOnly('series');
    final favorites = _homeFavoriteMemo.get((movies, series, _favorites), () => (
      movies: movies.where((m) => groups[_movieGroupKey(m)]!.any(_isMovieFavorite)).toList(),
      series: series.where(_isSeriesFavorite).toList(),
    ));
    final favMovies = favorites.movies;
    final favSeries = favorites.series;
    Widget movieTile(LocalLibraryItem item) {
      final versions = groups[_movieGroupKey(item)] ?? [item];
      return _PosterTile(
        key: ValueKey('home:${_movieKey(item)}'),
        metadata: _movieMeta(item),
        fallbackTitle: item.title,
        subtitle: (_resolved[_movieKey(item)]?.year ?? item.year)?.toString(),
        icon: Icons.movie_outlined,
        onTap: () => _openMovie(item, versions),
      );
    }
    // «Para esta noche»: the library itself, shuffled once a day so the
    // carousel changes daily without inventing recommendations.
    final now = DateTime.now();
    final seed = now.year * 10000 + now.month * 100 + now.day;
    int rank(String key) {
      var hash = seed;
      for (final unit in key.codeUnits) {
        hash = (hash * 31 + unit) & 0x7fffffff;
      }
      return hash;
    }
    final spotlight = _spotlightMemo.get((movies, series, extraMovies, extraSeries,
        _resolvedVersion, _addonRevision, _favorites, seed), () => <_SpotlightEntry>[
      for (final m in movies)
        (
          key: _movieKey(m),
          title: m.title,
          year: _resolved[_movieKey(m)]?.year ?? m.year,
          icon: Icons.movie_outlined,
          metadata: () => _movieMeta(m),
          open: () => _openMovie(m, groups[_movieGroupKey(m)] ?? [m]),
          play: () => _movieAddon(m) != null ? _openMovie(m, groups[_movieGroupKey(m)] ?? [m]) :
              _play(_bestVersion(groups[_movieGroupKey(m)] ?? [m])),
          favorite: (groups[_movieGroupKey(m)] ?? [m]).any(_isMovieFavorite),
          toggleFavorite: () => _toggleFavorite(_movieFavorite(m),
              oldKey: 'favorite:${_movieKey(m)}'),
        ),
      for (final x in series)
        (
          key: _seriesKey(x),
          title: _seriesTitle(x),
          year: null,
          icon: Icons.tv_rounded,
          metadata: () => _seriesMeta(x),
          open: () => _openSeries(x),
          play: () => _openSeries(x),
          favorite: _isSeriesFavorite(x),
          toggleFavorite: () => _toggleSeriesFavorite(x),
        ),
      for (final title in [...extraMovies, ...extraSeries])
        (
          key: _addonKey(title), title: _addonData(title).title ?? title.name,
          year: _addonData(title).year,
          icon: title.type == 'movie' ? Icons.movie_outlined : Icons.tv_rounded,
          metadata: () => _addonSpotlightMetadata(title),
          open: () => _openAddon(this.context, title),
          play: () async => _openAddon(this.context, title),
          favorite: false,
          toggleFavorite: null,
        ),
    ]..sort((a, b) => rank(a.key).compareTo(rank(b.key))));
    Widget seriesTile(LocalSeries item) => _PosterTile(
      key: ValueKey('home:${_seriesKey(item)}'),
      metadata: _seriesMeta(item),
      fallbackTitle: item.title.isNotEmpty ? item.title : 'TMDB ${item.tmdbId ?? ''}',
      subtitle: _seriesSubtitle(item),
      icon: Icons.tv_rounded,
      onTap: () => _openSeries(item),
    );
    final homeCards = _homeCardMemo.get((movies, series, extraMovies, extraSeries, _resolvedVersion, _addonRevision), () {
    final movieCards = <({String name, Widget Function() tile})>[
      for (final item in movies) (name: _resolved[_movieKey(item)]?.title ?? item.title, tile: () => movieTile(item)),
      for (final title in extraMovies) (name: _addonData(title).title ?? title.name, tile: () => _addonTile(this.context, title)),
    ]..sort((a,b) => _normalizeTitle(a.name).compareTo(_normalizeTitle(b.name)));
    final seriesCards = <({String name, Widget Function() tile})>[
      for (final item in series) (name: _resolved[_seriesKey(item)]?.title ?? _seriesTitle(item), tile: () => seriesTile(item)),
      for (final title in extraSeries) (name: _addonData(title).title ?? title.name, tile: () => _addonTile(this.context, title)),
    ]..sort((a,b) => _normalizeTitle(a.name).compareTo(_normalizeTitle(b.name)));
    return (movies: movieCards, series: seriesCards);
    });
    final movieCards = homeCards.movies;
    final seriesCards = homeCards.series;
    if (widget.cinematicHome) {
      return _buildCinematicHome(context, l10n, groups, movies, series,
          spotlight, movieTile, seriesTile, movieCards, seriesCards);
    }
    final arrivals = _homeArrivalMemo.get((movies, series, _arrivals), () => (
      movies: movies.where((m) => _lastArrival(groups[_movieGroupKey(m)] ?? [m]) > 0).toList()
        ..sort((a, b) => _lastArrival(groups[_movieGroupKey(b)] ?? [b]).compareTo(_lastArrival(groups[_movieGroupKey(a)] ?? [a]))),
      series: series.where((s) => _lastArrival(s.episodes) > 0).toList()
        ..sort((a, b) => _lastArrival(b.episodes).compareTo(_lastArrival(a.episodes))),
    ));
    return RefreshIndicator(
      onRefresh: _refreshLibrary,
      child: ListView(
        padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (_refreshing || (_addons?.syncing ?? false)) const LinearProgressIndicator(minHeight: 2),
          if (_addons?.syncing ?? false) Padding(padding: const EdgeInsets.all(8),
            child: Text(_label('Sincronizando · ${movieCards.length} películas · ${seriesCards.length} series',
                'Syncing · ${movieCards.length} movies · ${seriesCards.length} series'))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${_greeting()}\n',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                TextSpan(text: _label('Tu corriente de hoy', 'Your stream today'),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
              style: theme.textTheme.headlineSmall,
            ),
          ),
          if (spotlight.isNotEmpty) ...[
            _HomeSpotlight(
              entries: spotlight.take(7).toList(),
              label: _label('Para esta noche', 'For tonight'),
              watchNow: _label('Ver ahora', 'Watch now'),
              myList: _label('Mi lista', 'My list'),
              inMyList: _label('En mi lista', 'In my list'),
              onTint: (color) => _homeTint.value = color,
            ),
            const SizedBox(height: 18),
          ],
          if (widget.homeContinue != null) ...[
            widget.homeContinue!,
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: MareaWaveDivider(),
            ),
          ],
          if (movies.isNotEmpty || series.isNotEmpty)
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_label('Explorar tu catálogo', 'Explore your library'),
                  style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                for (final (tab, icon, es, en) in [
                  (0, Icons.collections_bookmark_outlined, 'Sagas en orden', 'Sagas in order'),
                  (1, Icons.trending_up, 'Tendencias del mes · TMDB', 'Monthly trends · TMDB'),
                  (2, Icons.star_outline, 'Mejores de todos los tiempos', 'All-time favourites'),
                ]) ListTile(contentPadding: EdgeInsets.zero, leading: Icon(icon),
                  title: Text(_label(es,en)), trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openSagaDiscovery(tab)),
              ],
            )),
          if (_arrivals.values.any((t) => t > 0))
            _HomeRail(
              title: _label('Novedades', 'New arrivals'),
              seeAll: _label('Ver todo', 'See all'),
              onSeeAll: _openNewArrivals,
              children: [
                for (final m in arrivals.movies.take(10)) movieTile(m),
                for (final item in arrivals.series.take(10)) seriesTile(item),
              ],
            ),
          if (movieCards.isNotEmpty)
            _HomeRail(
              title: '${l10n.libraryMovies} (${movieCards.length})',
              seeAll: _label('Ver todo', 'See all'),
              onSeeAll: () => _seeAll(0),
              children: [for (final row in movieCards.take(20)) row.tile()],
            ),
          if (seriesCards.isNotEmpty)
            _HomeRail(
              title: '${l10n.librarySeries} (${seriesCards.length})',
              seeAll: _label('Ver todo', 'See all'),
              onSeeAll: () => _seeAll(1),
              children: [for (final row in seriesCards.take(20)) row.tile()],
            ),
          if (favMovies.isNotEmpty || favSeries.isNotEmpty)
            _HomeRail(
              title: _label('Mi lista', 'My list'),
              seeAll: _label('Ver todo', 'See all'),
              onSeeAll: () => _selectDestination(2),
              children: [
                for (final m in favMovies.take(20)) movieTile(m),
                for (final x in favSeries.take(20)) seriesTile(x),
              ],
            ),
        ],
      ),
    );
  }


  final _cinemaMemo = CatalogProjection<({Map<int, DiscoveryEntry> byId, Set<int> available, List<DiscoveryEntry> popular, List<DiscoveryEntry> best, List<CinematicCollection> collections, List<SagaDefinition> sagas})>();
  final _cinemaArrivalMemo = CatalogProjection<List<({int time, Widget Function() tile})>>();
  final _spotlightByKeyMemo = CatalogProjection<Map<String, _SpotlightEntry>>();

  Widget _buildCinematicHome(
    BuildContext context,
    AppLocalizations l10n,
    Map<String, List<LocalLibraryItem>> groups,
    List<LocalLibraryItem> movies,
    List<LocalSeries> series,
    List<_SpotlightEntry> spotlight,
    Widget Function(LocalLibraryItem) movieTile,
    Widget Function(LocalSeries) seriesTile,
    List<({String name, Widget Function() tile})> movieCards,
    List<({String name, Widget Function() tile})> seriesCards,
  ) {
    final library = _discoveryEntries();
    final now = DateTime.now();
    final today = now.toIso8601String().substring(0, 10);
    final cinema = _cinemaMemo.get((library, _cinematicChart, _cinematicSagas, today, _spanish, _addons?.manifest), () {
      final byId = {for (final entry in library) entry.id: entry};
      final available = byId.keys.toSet();
      final sagas = (_addons?.manifest != null
          ? withVerifiedMovieCollections(_cinematicSagas, available,
              library.map((entry) => entry.metadata).whereType<MediaMetadata>())
          : normalizeMovieSagas(_cinematicSagas, available))
          .where((saga) => saga.available(available)
              .any((id) => cinematicHasArt(byId[id]?.metadata))).take(8).toList();
      return (byId: byId, available: available, popular: cinematicPopular(library, _cinematicChart),
          best: cinematicBest(library), collections: cinematicCollections(library, now, spanish: _spanish),
          sagas: sagas);
    });
    final byId = cinema.byId, available = cinema.available, popular = cinema.popular,
        best = cinema.best, collections = cinema.collections, sagas = cinema.sagas;
    final availableByKey = _spotlightByKeyMemo.get(spotlight, () =>
        {for (final entry in spotlight) entry.key: entry});
    if (_cinematicHeroDay != today ||
        !_cinematicHeroKeys.any(availableByKey.containsKey)) {
      // Only scan for artwork when the daily hero actually needs replacing.
      final illustrated = spotlight.where((entry) =>
          (_resolved[entry.key] ?? _addonResolved[entry.key])?.backdropUrl() != null).toList();
      _cinematicHeroDay = today;
      _cinematicHeroKeys = (illustrated.isEmpty ? spotlight : illustrated)
          .take(4).map((entry) => entry.key).toList();
    }
    final hero = [for (final key in _cinematicHeroKeys)
      if (availableByKey.containsKey(key)) availableByKey[key]!];
    final arrivals = _cinemaArrivalMemo.get((movies, series, _arrivals), () => <({int time, Widget Function() tile})>[
      for (final m in movies)
        (time: _lastArrival(groups[_movieGroupKey(m)] ?? [m]),
            tile: () => movieTile(m)),
      for (final x in series)
        (time: _lastArrival(x.episodes), tile: () => seriesTile(x)),
    ].where((row) => row.time > 0).toList()
      ..sort((a, b) => b.time.compareTo(a.time)));

    Widget rail(String es, String en, List<Widget> children, VoidCallback open) =>
        _HomeRail(title: _label(es, en), seeAll: _label('Ver todo', 'See all'),
          onSeeAll: open, children: children, television: widget.televisionHome);
    Widget discoveryTile(DiscoveryEntry entry, {int? rank}) => Stack(
      children: [
        _PosterTile(metadata: Future.value(entry.metadata),
          fallbackTitle: entry.title, subtitle: entry.year?.toString(),
          icon: entry.movie ? Icons.movie_outlined : Icons.tv_rounded,
          onTap: entry.open),
        if (rank != null)
          Positioned(left: 5, top: 5, child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(color: Colors.black87,
                  borderRadius: BorderRadius.circular(8)),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text('$rank', style: const TextStyle(
                    color: MareaColors.coral, fontSize: 32,
                    fontWeight: FontWeight.w900))),
            ),
          )),
      ],
    );
    Widget cover(String title, List<DiscoveryEntry> entries) {
      final illustrated = entries.where((e) => cinematicHasArt(e.metadata));
      final art = illustrated.isEmpty ? null : illustrated.first;
      return _CinematicCollectionCard(
        title: title, metadata: art?.metadata,
        onTap: () => _openCinematicEntries(title, entries),
      );
    }
    Widget heading(String title, VoidCallback? open) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
      child: Row(children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
        if (open != null) IconButton(
          tooltip: _label('Ver todo', 'See all'),
          onPressed: open, icon: const Icon(Icons.chevron_right)),
      ]),
    );
    return RefreshIndicator(
      onRefresh: _refreshLibrary,
      child: ListView(
        key: const PageStorageKey('marea-cinematic-home'),
        cacheExtent: widget.televisionHome ? 600 : null,
        padding: EdgeInsets.only(bottom: 30 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (_refreshing || (_addons?.syncing ?? false)) const LinearProgressIndicator(minHeight: 2),
          if (_addons?.syncing ?? false) Padding(padding: const EdgeInsets.all(8),
            child: Text(_label('Sincronizando · ${movieCards.length} películas · ${seriesCards.length} series',
                'Syncing · ${movieCards.length} movies · ${seriesCards.length} series'))),
          if (hero.isNotEmpty)
            _CinematicSpotlight(
              television: widget.televisionHome,
              entries: hero,
              watchNow: _label('Reproducir', 'Play'),
              openSeries: _label('Ver serie', 'View series'),
              myList: _label('Mi lista', 'My list'),
              inMyList: _label('En mi lista', 'In my list'),
            ),
          if (widget.homeContinue != null) widget.homeContinue!,
          if (widget.televisionHome && movieCards.isNotEmpty)
            rail('Películas', 'Movies', [for (final row in movieCards.take(20)) row.tile()], () => _seeAll(0)),
          if (widget.televisionHome && seriesCards.isNotEmpty)
            rail('Series', 'Series', [for (final row in seriesCards.take(20)) row.tile()], () => _seeAll(1)),
          if (arrivals.isNotEmpty)
            rail('Recién añadidos', 'Recently added',
              [for (final row in arrivals.take(20)) row.tile()], _openNewArrivals),
          if (popular.isNotEmpty)
            rail('Top ${popular.length} películas · TMDB', 'Top ${popular.length} movies · TMDB',
              [for (var i = 0; i < popular.length; i++)
                discoveryTile(popular[i], rank: i + 1)],
              () => _openCinematicEntries(_label('Popularidad semanal · TMDB',
                'Weekly popularity · TMDB'), popular)),
          if (sagas.isNotEmpty) ...[
            heading(_label('Universos y sagas', 'Universes and sagas'), () => _openSagaDiscovery()),
            SizedBox(height: 144, child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: sagas.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final saga = sagas[i];
                return SizedBox(width: 210, child: cover(saga.name, [
                  for (final id in saga.available(available)) byId[id]!,
                ]));
              },
            )),
          ],
          if (collections.isNotEmpty) ...[
            heading(_label('Colecciones para ti', 'Collections for you'), null),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20),
              child: LayoutBuilder(builder: (context, constraints) {
                final width = (constraints.maxWidth - 12) / 2;
                return Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final collection in collections)
                    SizedBox(width: width, height: 130,
                      child: cover(collection.title, collection.entries)),
                ]);
              })),
          ],
          if (best.isNotEmpty)
            rail('Las mejor valoradas · TMDB', 'Top rated · TMDB',
              [for (final item in best.take(15)) discoveryTile(item)],
              () => _openCinematicEntries(_label('Las mejor valoradas',
                'Top rated'), best)),
          // Existing monthly trends and progress stay reachable even when
          // metadata is still indexing or public charts have no intersection.
          Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: Wrap(
            spacing: 8, runSpacing: 8, children: [
              ActionChip(label: Text(_label('Sagas en orden', 'Sagas in order')),
                onPressed: () => _openSagaDiscovery()),
              ActionChip(label: Text(_label('Tendencias del mes · TMDB', 'Monthly trends · TMDB')),
                onPressed: () => _openSagaDiscovery(1)),
            ],
          )),
          if (!widget.televisionHome && movieCards.isNotEmpty)
            rail('${l10n.libraryMovies} (${movieCards.length})', '${l10n.libraryMovies} (${movieCards.length})',
              [for (final row in movieCards.take(20)) row.tile()], () => _seeAll(0)),
          if (!widget.televisionHome && seriesCards.isNotEmpty)
            rail('${l10n.librarySeries} (${seriesCards.length})', '${l10n.librarySeries} (${seriesCards.length})',
              [for (final row in seriesCards.take(20)) row.tile()], () => _seeAll(1)),
          if (movies.any((m) => (groups[_movieGroupKey(m)] ?? [m]).any(_isMovieFavorite)) ||
              series.any(_isSeriesFavorite))
            rail('Mi lista', 'My list', [
              for (final m in movies.where((m) => (groups[_movieGroupKey(m)] ?? [m]).any(_isMovieFavorite)).take(20)) movieTile(m),
              for (final x in series.where(_isSeriesFavorite).take(20)) seriesTile(x),
            ], () => _selectDestination(2)),
        ],
      ),
    );
  }

  void _openCinematicEntries(String title, List<DiscoveryEntry> entries) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) => Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView.builder(itemCount: entries.length, itemBuilder: (_, index) {
        final item = entries[index];
        return ListTile(
          leading: SizedBox(width: 40, height: 60, child: CatalogPoster(
            path: item.metadata?.posterUrl(width: 185), title: item.title,
            icon: item.movie ? Icons.movie_outlined : Icons.tv_rounded)),
          title: Text(item.title), subtitle: item.year == null ? null : Text('${item.year}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: item.open,
        );
      }),
    )));
  }

  /// Filtered + sorted catalog, recomputed only when an input changes
  /// (items, resolved metadata, query, sort, tab, favorites) instead of on
  /// every rebuild (metadata ticks, focus, snackbars...).
  ({
    Map<String, List<LocalLibraryItem>> groups,
    List<LocalLibraryItem> movies,
    List<LocalSeries> series,
    int movieTotal,
    int seriesTotal,
  }) _view() {
    final key = (_movies, _series, _resolvedVersion, _query, _sort, _destination, _favorites,
        _resolutionFilter, _hdrFilter, _genreFilter, _decadeFilter);
    final cached = _viewCache;
    if (cached != null && _viewCacheKey == key) return cached;
    final groups = _movieGroups();
    final baseMovies = groups.values.where((versions) =>
        (_destination != 2 || versions.any(_isMovieFavorite)) &&
        versions.any((item) => _matches(_movieKey(item), item.title))).toList();
    final movies = baseMovies.where(_movieFilterMatch)
        .map((versions) => versions.first).toList()
      ..sort((a, b) => _compare(_movieKey(a), a.title, a.year,
          _movieKey(b), b.title, b.year));
    final baseSeries = _seriesGroups().where((series) =>
        (_destination != 2 || _isSeriesFavorite(series)) &&
        _matches(_seriesKey(series), _seriesTitle(series))).toList();
    final seriesItems = baseSeries
        .where((series) => _metaFilterMatch(_seriesKey(series), null)).toList()
      ..sort((a, b) => _compare(_seriesKey(a), _seriesTitle(a), null,
          _seriesKey(b), _seriesTitle(b), null));
    _viewCacheKey = key;
    return _viewCache = (
      groups: groups,
      movies: movies,
      series: seriesItems,
      movieTotal: baseMovies.length,
      seriesTotal: baseSeries.length,
    );
  }

  bool get _filtering =>
      _resolutionFilter != null || _hdrFilter || _genreFilter != null || _decadeFilter != null;

  void _clearFilters() {
    _resolutionFilter = null;
    _hdrFilter = false;
    _genreFilter = null;
    _decadeFilter = null;
  }

  /// A movie passes when one of its versions has the chosen resolution and
  /// HDR flag (both on the same copy), and its metadata matches.
  bool _movieFilterMatch(List<LocalLibraryItem> versions) {
    if (_resolutionFilter != null || _hdrFilter) {
      final ok = versions.any((v) =>
          (_resolutionFilter == null || _qualityRank(v) == _resolutionFilter) &&
          (!_hdrFilter || _isHdr(v)));
      if (!ok) return false;
    }
    return _metaFilterMatch(_movieKey(versions.first), versions.first.year);
  }

  bool _metaFilterMatch(String key, int? fallbackYear) {
    final meta = _resolved[key];
    if (_genreFilter != null && !(meta?.genres.contains(_genreFilter) ?? false)) {
      return false;
    }
    if (_decadeFilter != null) {
      final year = meta?.year ?? fallbackYear;
      if (year == null || year ~/ 10 * 10 != _decadeFilter) return false;
    }
    return true;
  }

  String _decadeLabel(int decade) => _label('Años $decade', '${decade}s');

  /// Genres and decades present in the library, with how many titles each.
  ({Map<String, int> genres, Map<int, int> decades, int unresolved}) _filterOptions() {
    final genres = <String, int>{};
    final decades = <int, int>{};
    var unresolved = 0;
    void add(String key, int? fallbackYear) {
      final meta = _resolved[key];
      if (meta == null) unresolved++;
      for (final genre in meta?.genres ?? const <String>[]) {
        genres[genre] = (genres[genre] ?? 0) + 1;
      }
      final year = meta?.year ?? fallbackYear;
      if (year != null) decades[year ~/ 10 * 10] = (decades[year ~/ 10 * 10] ?? 0) + 1;
    }
    for (final versions in _movieGroups().values) {
      add(_movieKey(versions.first), versions.first.year);
    }
    for (final series in _seriesGroups()) {
      add(_seriesKey(series), null);
    }
    return (genres: genres, decades: decades, unresolved: unresolved);
  }

  Future<void> _pickFilter<T>({
    required String title,
    required List<(T, String)> options,
    required T? current,
    required void Function(T? value) apply,
    String? note,
  }) async {
    final pick = await showModalBottomSheet<_Pick<T>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.7,
            ),
            child: ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(note, style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    )),
                  ),
                ListTile(
                  title: Text(_label('Todos', 'All')),
                  trailing: current == null ? const Icon(Icons.check_rounded) : null,
                  onTap: () => Navigator.pop(context, _Pick<T>(null)),
                ),
                for (final (value, label) in options)
                  ListTile(
                    title: Text(label),
                    trailing: value == current ? const Icon(Icons.check_rounded) : null,
                    onTap: () => Navigator.pop(context, _Pick<T>(value)),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (pick != null && mounted) setState(() => apply(pick.value));
  }

  Future<void> _pickGenre() {
    final options = _filterOptions();
    final genres = options.genres.keys.toList()
      ..sort((a, b) => _normalizeTitle(a).compareTo(_normalizeTitle(b)));
    return _pickFilter<String>(
      title: _label('Géneros', 'Genres'),
      options: [for (final g in genres) (g, '$g (${options.genres[g]})')],
      current: _genreFilter,
      note: options.unresolved > 0
          ? _label('${options.unresolved} títulos aún sin ficha de TMDB no aparecen al filtrar por género.',
              '${options.unresolved} titles without TMDB details yet are left out of genre filters.')
          : null,
      apply: (value) => _genreFilter = value,
    );
  }

  Future<void> _pickDecade() {
    final decades = _filterOptions().decades;
    final keys = decades.keys.toList()..sort((a, b) => b.compareTo(a));
    return _pickFilter<int>(
      title: _label('Año de estreno', 'Release year'),
      options: [for (final d in keys) (d, '${_decadeLabel(d)} (${decades[d]})')],
      current: _decadeFilter,
      apply: (value) => _decadeFilter = value,
    );
  }

  /// Horizontal quick filters. Quality chips hide on the series tab.
  Widget _quickFilters() => Builder(builder: (context) {
        final tabs = DefaultTabController.maybeOf(context);
        if (tabs == null) return _filterRow(seriesTab: false);
        return AnimatedBuilder(
          animation: tabs,
          builder: (context, _) => _filterRow(seriesTab: tabs.index == 1),
        );
      });

  Widget _filterRow({required bool seriesTab}) {
    Widget chip(String label, bool selected, VoidCallback onTap) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: FilterChip(
            label: Text(label),
            selected: selected,
            showCheckmark: false,
            onSelected: (_) => onTap(),
          ),
        );
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          chip(_label('Todas', 'All'), !_filtering, () => setState(_clearFilters)),
          if (!seriesTab) ...[
            chip('4K', _resolutionFilter == 4, () => setState(
                () => _resolutionFilter = _resolutionFilter == 4 ? null : 4)),
            chip('1080p', _resolutionFilter == 3, () => setState(
                () => _resolutionFilter = _resolutionFilter == 3 ? null : 3)),
            chip('HDR', _hdrFilter, () => setState(() => _hdrFilter = !_hdrFilter)),
          ],
          if (_postersAvailable)
            chip(_genreFilter ?? _label('Géneros', 'Genres'), _genreFilter != null,
                () => unawaited(_pickGenre())),
          chip(_decadeFilter == null ? _label('Año', 'Year') : _decadeLabel(_decadeFilter!),
              _decadeFilter != null, () => unawaited(_pickDecade())),
        ],
      ),
    );
  }

  Widget _grid({
    required int count,
    required String emptyText,
    required Widget Function(int index) builder,
    ScrollController? controller,
  }) {
    return RefreshIndicator(
      onRefresh: _refreshLibrary,
      child: count == 0
          ? ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(48),
                  child: Text(emptyText, textAlign: TextAlign.center),
                ),
              ],
            )
          : GridView.builder(
              controller: controller,
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 170,
                mainAxisSpacing: 16,
                crossAxisSpacing: 12,
                childAspectRatio: 0.5,
              ),
              itemCount: count,
              itemBuilder: (context, index) => builder(index),
            ),
    );
  }
}

// Search has its own route, so Back never leaves a text field in the catalog.
class _TvLibrarySearchDialog extends StatefulWidget {
  const _TvLibrarySearchDialog({
    required this.initialQuery,
    required this.title,
    required this.cancel,
    required this.search,
  });

  final String initialQuery, title, cancel, search;

  @override
  State<_TvLibrarySearchDialog> createState() => _TvLibrarySearchDialogState();
}

class _TvLibrarySearchDialogState extends State<_TvLibrarySearchDialog> {
  late final _controller = TextEditingController(text: widget.initialQuery);
  late final _fieldFocus = dpadTraversalFocusNode(_controller);

  @override
  void dispose() {
    _fieldFocus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.escape ||
                event.logicalKey == LogicalKeyboardKey.goBack ||
                event.logicalKey == LogicalKeyboardKey.browserBack)) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _controller,
          focusNode: _fieldFocus,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: widget.title,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(widget.cancel)),
          FilledButton(onPressed: _submit, child: Text(widget.search)),
        ],
      ),
    );
  }
}

/// Afiş + başlık kartı; başlık TMDB'den gelirse onun adı gösterilir.
class _PosterTile extends StatelessWidget {
  const _PosterTile({
    super.key,
    required this.metadata,
    required this.fallbackTitle,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.onLongPress,
    this.focusNode,
  });

  final FocusNode? focusNode;
  final Future<MediaMetadata?> metadata;
  final String fallbackTitle;
  final String? subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<MediaMetadata?>(
      future: metadata,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final tile = InkWell(
          focusNode: focusNode,
          borderRadius: MareaShapes.drop,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 2 / 3,
                child: ClipRRect(
                  borderRadius: MareaShapes.drop,
                  child: CatalogPoster(
                    path: data?.posterUrl(width: 342),
                    icon: icon,
                    title: data?.title ?? fallbackTitle,
                    year: data?.year ?? int.tryParse(subtitle ?? ''),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                data?.title ?? fallbackTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        );
        return MareaTv.enabled
            ? MareaFocusHalo(radius: 18, scale: 1.06, child: tile)
            : tile;
      },
    );
  }
}

/// Count selectable resolutions, not underlying copies.
String _qualityCount(BuildContext context, List<LocalLibraryItem> versions) {
  final heads = visibleQualityVersions(versions);
  final qualities = heads.length;
  if (qualities > 1) {
    return _detailLabel(context, '$qualities calidades', '$qualities qualities');
  }
  return (heads.isEmpty ? null : versionInfoFor(heads.first).qualityLabel) ??
      _detailLabel(context, 'Versión disponible', 'Available version');
}

// Shared detail view: use available metadata without inventing fields.
String _detailLabel(BuildContext context, String es, String en) =>
    Localizations.localeOf(context).languageCode == 'es' ? es : en;

class _MediaDetailsHeader extends StatelessWidget {
  const _MediaDetailsHeader({required this.data, required this.title,
    required this.icon, this.fallbackYear, this.actions,
    this.tvActionsWidth = 520});

  final MediaMetadata? data;
  final String title;
  final IconData icon;
  final int? fallbackYear;

  /// Play / list / version controls, placed between the title and the
  /// synopsis (Bajamar layout).
  final Widget? actions;

  /// TV: how wide the actions column may grow (series put their episodes
  /// there).
  final double tvActionsWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = data;
    final year = info?.year ?? fallbackYear;
    final facts = <String>[
      if (year != null) '$year',
      if (info?.runtimeMinutes != null) '${info!.runtimeMinutes} min',
      if (info?.tmdbRating != null) 'TMDB ${info!.tmdbRating!.toStringAsFixed(1)}/10',
      if (info?.imdbRating != null) 'IMDb ${info!.imdbRating!.toStringAsFixed(1)}/10',
    ];
    final backdrop = info?.backdropUrl(width: 780);
    final poster = info?.posterUrl(width: 500);
    final top = MediaQuery.paddingOf(context).top;
    final (_, _, accent) = mareaPosterTone(title);
    final muted = theme.colorScheme.onSurfaceVariant;
    final posterWidth =
        (MediaQuery.sizeOf(context).width * 0.42).clamp(140.0, 200.0);
    if (MareaTv.enabled) {
      return _tvLayout(context, theme, info, facts, poster, accent, muted, top,
          year);
    }
    // Bajamar: the page is tinted by the screen's MareaAmbient; the poster
    // sits centred with a halo of its own colour, the official backdrop (if
    // any) only as a soft blurred glow behind it.
    return Stack(
      children: [
        if (backdrop != null)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 340 + top,
            child: IgnorePointer(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Colors.transparent],
                ).createShader(rect),
                child: Opacity(
                  opacity: 0.5,
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                    child: Image.network(
                      backdrop,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, top + kToolbarHeight, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: posterWidth,
                  height: posterWidth * 1.5,
                  decoration: BoxDecoration(
                    borderRadius: MareaShapes.drop,
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.4),
                        blurRadius: 44,
                        spreadRadius: -8,
                        offset: const Offset(0, 18),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: MareaShapes.drop,
                    child: CatalogPoster(
                      path: poster, icon: icon, title: title, year: year),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (facts.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  facts.join(' · '),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
              ],
              if (info != null && info.genres.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  info.genres.join(' · '),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
              if (actions != null) ...[
                const SizedBox(height: 20),
                actions!,
              ],
              // Without an overview the section is left out instead of saying so.
              if (info?.overview?.trim().isNotEmpty ?? false) ...[
                const SizedBox(height: 20),
                Text(_detailLabel(context, 'Sinopsis', 'Overview'),
                    style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(info!.overview!),
              ],
              if (info?.director != null) ...[
                const SizedBox(height: 16),
                Text(_detailLabel(context, 'Dirección', 'Director'),
                    style: theme.textTheme.titleMedium),
                Text(info!.director!),
              ],
              if (info != null && info.cast.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(_detailLabel(context, 'Reparto', 'Cast'),
                    style: theme.textTheme.titleMedium),
                Text(info.cast.join(' · ')),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

extension on _MediaDetailsHeader {
  /// TV detail (10-foot): poster on the left with its halo, title, facts,
  /// actions and synopsis on the right; nothing stretches the full width.
  Widget _tvLayout(BuildContext context, ThemeData theme, MediaMetadata? info,
      List<String> facts, String? poster, Color accent, Color muted,
      double top, int? year) {
    return Padding(
      padding: EdgeInsets.fromLTRB(56, top + kToolbarHeight, 56, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 240,
            height: 360,
            decoration: BoxDecoration(
              borderRadius: MareaShapes.drop,
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.45),
                  blurRadius: 48,
                  spreadRadius: -6,
                  offset: const Offset(0, 18),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: MareaShapes.drop,
              child: CatalogPoster(
                  path: poster, icon: icon, title: title, year: year),
            ),
          ),
          const SizedBox(width: 48),
          Expanded(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: tvActionsWidth + 160),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                  if (facts.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(facts.join('  ·  '),
                        style: theme.textTheme.titleMedium
                            ?.copyWith(color: muted)),
                  ],
                  if (info != null && info.genres.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(info.genres.join(' · '),
                        style: theme.textTheme.bodyLarge
                            ?.copyWith(color: muted)),
                  ],
                  if (actions != null) ...[
                    const SizedBox(height: 24),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: tvActionsWidth),
                      child: actions!,
                    ),
                  ],
                  if (info?.overview?.trim().isNotEmpty ?? false) ...[
                    const SizedBox(height: 24),
                    Text(
                      info!.overview!,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ],
                  if (info?.director != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      '${_detailLabel(context, 'Dirección', 'Director')}: ${info!.director!}',
                      style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                    ),
                  ],
                  if (info != null && info.cast.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${_detailLabel(context, 'Reparto', 'Cast')}: ${info.cast.take(6).join(' · ')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: muted),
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
}

class _FavoriteButton extends StatefulWidget {
  const _FavoriteButton({required this.selected, required this.onToggle,
    this.compact = false});
  final bool selected;
  final Future<bool> Function() onToggle;

  /// Round glass heart next to «Reproducir» (Bajamar).
  final bool compact;

  @override
  State<_FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<_FavoriteButton> {
  late bool _selected = widget.selected;
  bool _busy = false;

  Future<void> _toggle() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final selected = await widget.onToggle();
      if (mounted) setState(() => _selected = selected);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_detailLabel(context, 'No se pudo guardar la lista.', 'Could not save your list.'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.compact
      ? MareaGlassIconButton(
          icon: _selected ? Icons.favorite : Icons.favorite_border,
          color: _selected ? MareaColors.coral : null,
          size: 52,
          tooltip: _selected
              ? _detailLabel(context, 'En mi lista', 'In my list')
              : _detailLabel(context, 'Añadir a mi lista', 'Add to my list'),
          onPressed: _busy ? null : _toggle,
        )
      : OutlinedButton.icon(
    onPressed: _busy ? null : _toggle,
    icon: Icon(_selected ? Icons.favorite : Icons.favorite_border),
    label: Text(_selected
        ? _detailLabel(context, 'En mi lista', 'In my list')
        : _detailLabel(context, 'Añadir a mi lista', 'Add to my list')),
  );
}

class _MovieDetailsScreen extends StatefulWidget {
  const _MovieDetailsScreen({required this.item, required this.metadata,
    required this.versions, required this.onPlay, required this.onRemove,
    required this.favorite, required this.onFavorite, this.addonAction, this.onAutoPlay});
  final LocalLibraryItem item;
  final VoidCallback? Function(BuildContext, MediaMetadata?)? addonAction;
  final Future<void> Function(BuildContext, MediaMetadata?, LocalLibraryItem)? onAutoPlay;
  final Future<MediaMetadata?> metadata;
  final List<LocalLibraryItem> versions;
  final Future<void> Function(LocalLibraryItem) onPlay;
  final Future<bool> Function(LocalLibraryItem) onRemove;
  final bool favorite;
  final Future<bool> Function() onFavorite;

  @override
  State<_MovieDetailsScreen> createState() => _MovieDetailsScreenState();
}

class _MovieDetailsScreenState extends State<_MovieDetailsScreen> {
  late final List<LocalLibraryItem> _versions = List.of(widget.versions);
  bool _removing = false;
  bool _autoBusy = false;
  bool _manualQuality = false;

  Future<void> _autoPlay(BuildContext context, MediaMetadata? data, LocalLibraryItem selected) async {
    if (_autoBusy) return;
    setState(() => _autoBusy = true);
    try {
      if (_manualQuality || widget.onAutoPlay == null) { await widget.onPlay(selected); }
      else { await widget.onAutoPlay!(context, data, selected); }
    } finally { if (mounted) setState(() => _autoBusy = false); }
  }

  Future<void> _remove(LocalLibraryItem version) async {
    if (_removing) return;
    setState(() => _removing = true);
    try {
      if (await widget.onRemove(version) && mounted) {
        setState(() => _versions.removeWhere((item) => item.nzbPath == version.nzbPath));
        if (_versions.isEmpty) Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  late LocalLibraryItem _selected = _bestVersion(_versions);

  Future<void> _chooseQuality() async {
    final picked = await showVersionPicker(context,
        versions: _versions, selected: _selected);
    if (picked != null && mounted) setState(() { _selected = picked; _manualQuality = true; });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MediaMetadata?>(
      future: widget.metadata,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final title = data?.title ?? widget.item.title;
        final addon = widget.addonAction?.call(context, data);
        if (_versions.isNotEmpty &&
            !visibleQualityVersions(_versions).any((v) => v.nzbPath == _selected.nzbPath)) {
          _selected = _bestVersion(_versions);
        }
        final selected = _selected;
        return MareaAmbient(
          tint: mareaAmbientTint(context, title),
          center: const Alignment(0, -0.9),
          child: Scaffold(
          backgroundColor: Colors.transparent,
          extendBodyBehindAppBar: true,
          appBar: AppBar(backgroundColor: Colors.transparent),
          body: ListView(padding: const EdgeInsets.only(bottom: 28), children: [
            if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator(minHeight: 2),
            _MediaDetailsHeader(data: data, title: title,
                fallbackYear: widget.item.year, icon: Icons.movie_outlined,
                actions: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: FilledButton.icon(
                  autofocus: MareaTv.enabled,
                  onPressed: _removing || _autoBusy ? null : () => _autoPlay(context, data, selected),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(addon == null || _manualQuality ? AppLocalizations.of(context).play : 'Reproducir · Auto'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                )),
                const SizedBox(width: 10),
                _FavoriteButton(selected: widget.favorite,
                    onToggle: widget.onFavorite, compact: true),
              ]),
              if (addon != null) ...[
                 const SizedBox(height: 8),
                 Row(children: [
                   Expanded(child: OutlinedButton(onPressed: _autoBusy ? null : () => widget.onPlay(selected),
                       child: const Text('Biblioteca'))),
                   const SizedBox(width: 8),
                   Expanded(child: OutlinedButton(onPressed: _autoBusy ? null : addon,
                       child: const Text('Addon'))),
                 ]),
               ],
               if (SendToTv.enabled && !CloudLibrary.isCloudPath(selected.nzbPath)) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _removing ? null : () => unawaited(showSendToTv(context,
                      nzbPath: selected.nzbPath, title: title)),
                  icon: const Icon(Icons.tv_rounded),
                  label: Text(_detailLabel(context, 'Enviar a la TV', 'Send to TV')),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                ),
              ],
              // Castellano trailer only; absent when there is none.
              CastilianTrailerButton(mediaType: 'movie',
                  tmdbId: widget.item.tmdbId ?? int.tryParse(data?.tmdbId ?? ''),
                  title: title),
              const SizedBox(height: 12),
              // One tap per resolution; detailed cards show the same representatives.
              QualityPills(
                versions: _versions,
                selected: selected,
                onSelect: (v) => setState(() { _selected = v; _manualQuality = true; }),
                onShowAll: _removing ? null : _chooseQuality,
                actions: [
                  IconButton(icon: const Icon(Icons.info_outline),
                    tooltip: _detailLabel(context, 'Información técnica', 'Technical details'),
                    onPressed: () => showDialog<void>(context: context, builder: (ctx) => AlertDialog(
                      title: Text(_detailLabel(context, 'Información técnica', 'Technical details')),
                      content: SingleChildScrollView(child: SelectableText('${selected.releaseName}\n\n${selected.nzbPath}')),
                      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))]))),
                  if (selected.imported) IconButton(
                    onPressed: _removing ? null : () => _remove(selected),
                    icon: const Icon(Icons.delete_outline),
                    tooltip: _detailLabel(context, 'Eliminar esta copia', 'Delete this copy')),
                ],
              ),
            ])),
          ]),
        ));
      },
    );
  }
}

/// HDR in any form (HDR, HDR10, HDR10+, Dolby Vision), from the release name.
bool _isHdr(LocalLibraryItem item) => RegExp(
      r'\b(hdr|hdr10|hdr10\+|hdr10plus|dv|dovi|dolby[ ._-]?vision)\b',
    ).hasMatch(item.releaseName.toLowerCase()) ||
    item.releaseName.toLowerCase().contains('hdr10+');

/// Result of a filter sheet: [value] null means "all"; a null pick means
/// the sheet was dismissed without a choice.
class _Pick<T> {
  const _Pick(this.value);
  final T? value;
}

int _qualityRank(LocalLibraryItem item) => versionInfoFor(item).rank;

/// The version the selector marks «Recomendada» (Spanish audio, the best
/// resolution this device plays well); the first one when there is no choice.
LocalLibraryItem _bestVersion(List<LocalLibraryItem> versions) {
  final heads = visibleQualityVersions(versions);
  final badges = versionBadges(
    [for (final v in heads) versionInfoFor(v)],
    maxRank: deviceMaxRank(),
  );
  final index = badges.indexWhere((b) => b.contains(VersionBadge.recommended));
  return heads[index < 0 ? 0 : index];
}

/// Bir dizinin bölümleri, sezonlara göre.
class _SeriesScreen extends StatefulWidget {
  const _SeriesScreen({
    required this.series,
    required this.metadata,
    required this.onPlay,
    required this.onActions,
    required this.favorite,
    required this.onFavorite,
    this.addonAction, this.onAutoPlay,
  });

  final LocalSeries series;
  final VoidCallback? Function(BuildContext, MediaMetadata?)? addonAction;
  final Future<void> Function(BuildContext, LocalLibraryItem, Future<void> Function(LocalLibraryItem))? onAutoPlay;
  final Future<MediaMetadata?> metadata;
  final Future<void> Function(LocalLibraryItem item) onPlay;
  final Future<bool> Function(LocalLibraryItem item) onActions;
  final bool favorite;
  final Future<bool> Function() onFavorite;

  @override
  State<_SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<_SeriesScreen> {
  late List<LocalLibraryItem> _episodes = [...widget.series.episodes];
  int? _selectedSeason;
  final _catalog = CatalogService();
  final Map<(int, int), CatalogEpisode> _episodeInfo = {};
  List<CatalogSeason> _officialSeasons = const [];
  String? _seriesStatus;
  bool _watchBusy = false;
  bool _watchLoaded = false;
  int _progressGeneration = 0;

  void _onWatchedChanged() => unawaited(_loadProgress());
  final Set<String> _watchedPaths = {};
  final Map<String, double> _progressByPath = {};
  bool _requestedMetadata = false;
  bool _playing = false;
  bool _metadataLoading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requestedMetadata) return;
    _requestedMetadata = true;
    WatchedEpisodeStore.changes.addListener(_onWatchedChanged);
    final language = Localizations.localeOf(context).toLanguageTag();
    unawaited(_loadEpisodeMetadata(language));
    unawaited(_loadProgress());
  }

  Future<void> _loadProgress() async {
    final generation = ++_progressGeneration;
    try {
      final watched = await WatchedEpisodeStore().load();
      final history = await PlaybackHistoryStore().load();
      if (!mounted || generation != _progressGeneration) return;
      setState(() {
        _watchLoaded = true;
        _watchedPaths
          ..clear()
          ..addAll(watched.map((e) => e.nzbPath));
        _progressByPath
          ..clear()
          ..addEntries(history.map((e) => MapEntry(e.nzbPath, e.progress)));
      });
    } catch (_) {}
  }

  Future<void> _loadEpisodeMetadata(String language) async {
    try {
      final data = await widget.metadata;
      final id = widget.series.tmdbId ?? int.tryParse(data?.tmdbId ?? '');
      if (id == null || !mounted) return;
      final details = await _catalog.tvDetails(id, language: language);
      if (!mounted) return;
      setState(() {
        _officialSeasons = details?.seasons ?? const [];
        _seriesStatus = details?.status;
      });
      // Fetch one request per season, never per file or alternative version.
      final seasons = <int>{
        ..._episodes.map((e) => e.season).whereType<int>(),
        if (_officialSeasons.isNotEmpty) _officialSeasons.last.seasonNumber,
      }.toList()..sort((a, b) => b.compareTo(a));
      for (final season in seasons.take(30)) {
        if (!mounted) return;
        final episodes = await _catalog.seasonEpisodes(id, season, language: language);
        if (!mounted) return;
        setState(() {
          for (final episode in episodes) {
            _episodeInfo[(episode.seasonNumber, episode.episodeNumber)] = episode;
          }
        });
      }
    } catch (_) {
      // Metadata is optional; the local episode list always remains playable.
    } finally {
      if (mounted) setState(() => _metadataLoading = false);
    }
  }

  bool _watched(List<LocalLibraryItem> versions) =>
      versions.any((e) => _watchedPaths.contains(e.nzbPath));

  Future<void> _setWatched(List<LocalLibraryItem> items, bool watched,
      {bool entireSeries = false}) async {
    if (_watchBusy || !_watchLoaded || _playing) return;
    if (entireSeries) {
      final confirmed = await showDialog<bool>(context: context, builder: (ctx) =>
        AlertDialog(
          title: Text(watched
              ? _detailLabel(ctx, 'Marcar toda la serie como vista', 'Mark entire series watched')
              : _detailLabel(ctx, 'Desmarcar toda la serie', 'Mark entire series unwatched')),
          content: Text(_detailLabel(ctx,
              'Se aplicará a los capítulos que tienes actualmente en la biblioteca, en todas sus calidades.',
              'This applies to episodes currently in your library, in all qualities.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: Text(_detailLabel(ctx, 'Cancelar', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true),
                child: Text(_detailLabel(ctx, 'Confirmar', 'Confirm'))),
          ],
        ));
      if (confirmed != true || !mounted || _watchBusy || _playing) return;
    }
    setState(() => _watchBusy = true);
    try {
      final paths = {for (final item in items) item.nzbPath: item.releaseName};
      await WatchedEpisodeStore().setPathsWatched(paths, watched: watched);
      if (watched) await PlaybackHistoryStore().removePaths(paths.keys.toSet());
      await _loadProgress();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_detailLabel(context, 'No se pudo guardar el estado de visionado.',
            'Could not save watched status.'))));
    } finally {
      if (mounted) setState(() => _watchBusy = false);
    }
  }

  Future<void> _playSeries(LocalLibraryItem first) async {
    if (_playing || _watchBusy) return;
    setState(() => _playing = true);
    try {
      var item = first;
      while (mounted) {
        final seasonDetails = _officialSeasons.where((s) => s.seasonNumber == item.season).firstOrNull;
        final nextVersions = nextLibraryEpisode(_episodes, item,
            expectedSeasonEpisodes: seasonDetails?.episodeCount);
        final next = nextVersions.isEmpty ? null : _bestVersion(nextVersions);
        // Desktop tabs have their own route lifecycle; don't hijack a tab.
        if (PlaybackTabsCoordinator.isEnabled) {
          await widget.onPlay(item);
          break;
        }
        final language = Localizations.localeOf(context).languageCode;
        final run = LibraryEpisodeRun(item.nzbPath,
            next == null ? null : nowWatchingTitle(
              formatPlaybackTitle(title: widget.series.title, season: next.season,
                episode: next.episode, languageCode: language),
              languageCode: language));
        LibraryEpisodeRun.active = run;
        try {
          await widget.onPlay(item);
        } finally {
          if (identical(LibraryEpisodeRun.active, run)) LibraryEpisodeRun.active = null;
        }
        if (!mounted) break;
        await _loadProgress();
        if (!run.advance || next == null) break;
        item = next;
      }
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  void _showCalendar() {
    final owned = _episodes.map((e) => (e.season, e.episode)).toSet();
    final dates = _episodeInfo.values.where((e) =>
        !owned.contains((e.seasonNumber, e.episodeNumber)) && e.airDate != null).toList()
      ..sort((a, b) => a.airDate!.compareTo(b.airDate!));
    final today = DateTime.now();
    final dateOnly = DateTime(today.year, today.month, today.day);
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(_detailLabel(ctx, 'Calendario de episodios', 'Episode calendar')),
      content: SizedBox(width: 440, child: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
        children: [
          if (_metadataLoading) const LinearProgressIndicator(),
          if (_officialSeasons.isEmpty)
            Text(_detailLabel(ctx, 'No hay datos de temporadas disponibles.', 'No season data available.')),
          for (final season in _officialSeasons)
            Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(
              '${_detailLabel(ctx, "Temporada", "Season")} ${season.seasonNumber}: '
              '${owned.where((e) => e.$1 == season.seasonNumber).length}/${season.episodeCount} '
              '${_detailLabel(ctx, "en biblioteca", "in library")}')),
          if (dates.isNotEmpty) const Divider(),
          for (final e in dates)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${e.code} · ${e.name}'),
              subtitle: Text('${e.airDate} · ${(DateTime.tryParse(e.airDate!)?.isAfter(dateOnly) ?? false)
                  ? _detailLabel(ctx, "Próximo", "Upcoming")
                  : _detailLabel(ctx, "No disponible en biblioteca", "Not in library")}'),
            ),
        ],
      ))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
    ));
  }
  // TV: the remote starts on the first episode shown.
  final _tvFirstEpisode = FocusNode(debugLabel: 'tv first episode');
  bool _tvFocusPlaced = false;

  @override
  void dispose() {
    WatchedEpisodeStore.changes.removeListener(_onWatchedChanged);
    _catalog.dispose();
    _tvFirstEpisode.dispose();
    super.dispose();
  }

  Future<void> _actions(LocalLibraryItem item) async {
    final removed = await widget.onActions(item);
    if (!removed || !mounted) return;
    setState(() {
      _episodes = _episodes.where((e) => e.nzbPath != item.nzbPath).toList();
      if (!_episodes.any((e) => e.season == _selectedSeason)) {
        _selectedSeason = null;
      }
    });
    if (_episodes.isEmpty) Navigator.of(context).pop();
  }

  /// TV: each episode is a glass row with the focus halo.
  Widget _tvEpisode(Widget tile) {
    if (!MareaTv.enabled) return tile;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: MareaFocusHalo(
        radius: 16,
        scale: 1.02,
        child: MareaGlass(
          borderRadius: BorderRadius.circular(16),
          child: Material(type: MaterialType.transparency, child: tile),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final rows = <Widget>[];
    var shownEpisodes = 0;
    int? season;
    final seasons = _episodes.map((e) => e.season).whereType<int>().toSet().toList()..sort();
    final episodeGroups = <String, List<LocalLibraryItem>>{};
    for (final item in _episodes) {
      episodeGroups.putIfAbsent('${item.season}:${item.episode}', () => []).add(item);
    }
    for (final versions in episodeGroups.values) {
      final item = versions.first;
      if (_selectedSeason != null && item.season != _selectedSeason) continue;
      if (item.season != season) {
        season = item.season;
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
            child: Text(
              l10n.librarySeason('$season'),
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      }
      final code = '${item.season}x${item.episode.toString().padLeft(2, '0')}';
      final firstEpisode = shownEpisodes++ == 0;
      final info = _episodeInfo[(item.season, item.episode)];
      final watched = _watched(versions);
      final progress = versions.map((e) => _progressByPath[e.nzbPath] ?? 0.0).fold<double>(0, (a, b) => a > b ? a : b);
      rows.add(
        _tvEpisode(ListTile(
          focusNode: MareaTv.enabled && firstEpisode ? _tvFirstEpisode : null,
          leading: info?.stillPath != null
              ? ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.network(
                  'https://image.tmdb.org/t/p/w185${info!.stillPath}',
                  width: 84, height: 48, fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => CircleAvatar(child: Text('${item.episode}'))))
              : CircleAvatar(child: Text('${item.episode}')),
          // Without an episode name the title says "Capítulo 3" and the code
          // stays in the subtitle, instead of "1x03" twice.
          title: Text(info != null && info.name.isNotEmpty ? info.name :
              item.episodeTitle ?? _detailLabel(context, 'Capítulo ${item.episode}', 'Episode ${item.episode}')),
          subtitle: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text([code, if (versions.length > 1) _qualityCount(context, versions),
              if (info?.runtimeMinutes != null) '${info!.runtimeMinutes} min',
              if (info?.airDate != null) info!.airDate!,
              if (watched) _detailLabel(context, 'Visto', 'Watched')].join(' · ')),
            if (info?.overview?.isNotEmpty ?? false)
              Text(info!.overview!, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (!watched && progress > 0) LinearProgressIndicator(value: progress),
          ]),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: watched
                  ? _detailLabel(context, 'Marcar como no visto', 'Mark unwatched')
                  : _detailLabel(context, 'Marcar como visto', 'Mark watched'),
              icon: Icon(watched ? Icons.check_circle : Icons.check_circle_outline,
                  color: watched ? theme.colorScheme.primary : null),
              onPressed: !_watchLoaded || _watchBusy || _playing
                  ? null : () => _setWatched(versions, !watched),
            ),
            if (SendToTv.enabled && !CloudLibrary.isCloudPath(_bestVersion(versions).nzbPath))
              IconButton(
                tooltip: _detailLabel(context, 'Enviar a la TV', 'Send to TV'),
                icon: const Icon(Icons.tv_rounded),
                onPressed: () => unawaited(showSendToTv(context,
                    nzbPath: _bestVersion(versions).nzbPath,
                    title: '${widget.series.title.isNotEmpty ? widget.series.title : item.title} $code')),
              ),
            const Icon(Icons.play_arrow_rounded),
          ]),
          onTap: () async {
            if (visibleQualityVersions(versions).length == 1) {
              final selected = _bestVersion(versions);
              if (widget.onAutoPlay != null) {
                await widget.onAutoPlay!(context, selected, _playSeries);
              } else { await _playSeries(selected); }
              return;
            }
            final selected = await showVersionPicker(context,
                versions: versions,
                title: item.episodeTitle ?? code,
                onRemove: (copy) { if (mounted) unawaited(_actions(copy)); },
                onInfo: (copy) => showDialog<void>(context: context, builder: (ctx) => AlertDialog(
                  title: Text(_detailLabel(context, 'Información técnica', 'Technical details')),
                  content: SingleChildScrollView(child: SelectableText('${copy.releaseName}\n\n${copy.nzbPath}')),
                  actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))])));
            if (mounted && selected != null) await _playSeries(selected);
          },
          onLongPress: visibleQualityVersions(versions).length == 1
              ? () => _actions(_bestVersion(versions)) : null,
        )),
      );
    }
    final unwatched = episodeGroups.values.where((versions) => !_watched(versions)).toList();
    final watchState = LibraryWatchState(_episodes, _watchedPaths);
    final allWatched = watchState.allAvailableWatched;
    final seriesFinished = watchState.seriesFinished(_seriesStatus, _officialSeasons);
    // Resume an in-progress episode before starting a new one.
    final inProgress = unwatched.where((versions) =>
        versions.any((e) => (_progressByPath[e.nzbPath] ?? 0) > 0)).toList();
    final resume = inProgress.isNotEmpty ? inProgress.first : (unwatched.isNotEmpty ? unwatched.first : null);
    final resumeItem = resume == null ? null : resume.firstWhere(
      (e) => (_progressByPath[e.nzbPath] ?? 0) > 0, orElse: () => _bestVersion(resume));
    final episodesHeader = Padding(
      padding: EdgeInsets.symmetric(horizontal: MareaTv.enabled ? 16 : 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l10n.libraryEpisodes('${episodeGroups.length}'),
            style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Text('${episodeGroups.length - unwatched.length}/${episodeGroups.length} '
            '${_detailLabel(context, "vistos", "watched")}'),
        if (allWatched)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.check_circle, color: theme.colorScheme.primary),
            title: Text(seriesFinished
                ? _detailLabel(context, 'Serie vista', 'Series finished')
                : _detailLabel(context, 'Todos los capítulos disponibles vistos', 'All available episodes watched')),
          ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (resumeItem != null)
            FilledButton.icon(onPressed: () => _playSeries(resumeItem),
              icon: const Icon(Icons.play_arrow),
              label: Text(_detailLabel(context, 'Continuar serie', 'Continue series'))),
          OutlinedButton.icon(
            onPressed: !_watchLoaded || _watchBusy || _playing || _episodes.isEmpty
                ? null : () => _setWatched(_episodes, !allWatched, entireSeries: true),
            icon: Icon(allWatched ? Icons.undo : Icons.done_all),
            label: Text(allWatched
                ? _detailLabel(context, 'Desmarcar todos', 'Mark all unwatched')
                : _detailLabel(context, 'Marcar todos como vistos', 'Mark all watched'))),
          OutlinedButton.icon(onPressed: _showCalendar,
            icon: const Icon(Icons.calendar_month),
            label: Text(_detailLabel(context, 'Calendario', 'Calendar'))),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(label: Text(_detailLabel(context, 'Todas', 'All')),
            selected: _selectedSeason == null,
            onSelected: (_) => setState(() => _selectedSeason = null)),
          for (final number in seasons)
            ChoiceChip(label: Text(l10n.librarySeason('$number')),
              selected: _selectedSeason == number,
              onSelected: (_) => setState(() => _selectedSeason = number)),
        ]),
      ]),
    );
    if (MareaTv.enabled && shownEpisodes > 0 && !_tvFocusPlaced) {
      _tvFocusPlaced = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tvFirstEpisode.requestFocus();
      });
    }
    return FutureBuilder<MediaMetadata?>(
      future: widget.metadata,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final addon = widget.addonAction?.call(context, data);
        final title =
            data?.title ??
            (widget.series.title.isNotEmpty
                ? widget.series.title
                : 'TMDB ${widget.series.tmdbId ?? ''}');
        return MareaAmbient(
          tint: mareaAmbientTint(context, title),
          center: const Alignment(0, -0.9),
          child: Scaffold(
          backgroundColor: Colors.transparent,
          extendBodyBehindAppBar: true,
          appBar: AppBar(backgroundColor: Colors.transparent),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator(minHeight: 2),
              _MediaDetailsHeader(data: data, title: title, icon: Icons.tv_rounded,
                  tvActionsWidth: 760,
                  actions: Column(
                    crossAxisAlignment: MareaTv.enabled
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                    _FavoriteButton(selected: widget.favorite, onToggle: widget.onFavorite),
                    if (addon != null) OutlinedButton.icon(onPressed: addon,
                        icon: const Icon(Icons.extension_outlined),
                        label: const Text('Addon · Ver episodios')),
                    if (addon != null) const Text('Biblioteca · Episodios guardados'),
                    // The series trailer, never an episode's.
                    CastilianTrailerButton(mediaType: 'tv',
                        tmdbId: widget.series.tmdbId ?? int.tryParse(data?.tmdbId ?? ''),
                        title: title),
                    // TV: episodes beside the poster instead of below it.
                    if (MareaTv.enabled) ...[
                      const SizedBox(height: 8),
                      episodesHeader,
                      ...rows,
                    ],
                  ])),
              if (!MareaTv.enabled) ...[
                const SizedBox(height: 16),
                episodesHeader,
                ...rows,
              ],
            ],
          ),
        ));
      },
    );
  }
}

/// Horizontal poster rail with a header and a "see all" link (Marea home).
class _HomeRail extends StatelessWidget {
  const _HomeRail({
    required this.title,
    required this.seeAll,
    required this.onSeeAll,
    required this.children,
    this.television = false,
  });

  final bool television;
  final String title;
  final String seeAll;
  final VoidCallback onSeeAll;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(title, style: theme.textTheme.titleLarge),
              ),
              TextButton(onPressed: onSeeAll, child: Text(seeAll)),
            ],
          ),
        ),
        SizedBox(
          height: television ? 294 : 268,
          child: ListView.separated(
            cacheExtent: television ? 400 : null,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: children.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, index) =>
                SizedBox(width: television ? 150 : 132, child: children[index]),
          ),
        ),
      ],
    );
  }
}

typedef _DockLabels = ({
  String home,
  String catalog,
  String continueWatching,
  String favorites,
  String settings,
});

/// Floating Marea dock: two destinations each side of a central logo button
/// that opens "continue watching". Index 3 (settings) is an action.
class _MareaDock extends StatelessWidget {
  const _MareaDock({
    required this.selected,
    required this.labels,
    required this.onSelect,
  });

  final int selected;
  final _DockLabels labels;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    Widget item(int index, IconData icon, IconData activeIcon, String label) {
      final active = selected == index;
      final color = active
          ? MareaColors.coral
          : theme.colorScheme.onSurfaceVariant;
      return Expanded(
        child: Semantics(
          selected: active,
          button: true,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => onSelect(index),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedScale(
                    scale: active ? 1.08 : 1,
                    duration: MareaMotion.duration,
                    curve: MareaMotion.curve,
                    child: Icon(active ? activeIcon : icon, color: color, size: 24),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: active ? theme.colorScheme.onSurface : color,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final centerActive = selected == 1;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 8)),
            ],
          ),
          // Bajamar glass: the page scrolls, frosted, under the dock.
          child: MareaGlass(
            blur: true,
            borderRadius: BorderRadius.circular(26),
            fillColor: dark ? const Color(0xA6121922) : const Color(0xCCFFFFFF),
            child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(
              children: [
                item(4, Icons.home_outlined, Icons.home_rounded, labels.home),
                item(0, Icons.video_library_outlined, Icons.video_library_rounded, labels.catalog),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Tooltip(
                    message: labels.continueWatching,
                    child: Semantics(
                      button: true,
                      selected: centerActive,
                      label: labels.continueWatching,
                      excludeSemantics: true,
                      child: Material(
                        color: MareaColors.coral,
                        shape: CircleBorder(
                          side: BorderSide(
                            color: centerActive ? MareaColors.lagoon : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => onSelect(1),
                          child: const SizedBox.square(
                            dimension: 56,
                            child: Center(
                              // Dark play on coral; the tide a lighter
                              // tone so «Marea alta» still reads.
                              child: MareaMark(
                                size: 26,
                                waveColor: Color(0xFF8C3D24),
                                playColor: MareaColors.onCoral,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                item(2, Icons.favorite_border, Icons.favorite, labels.favorites),
                item(3, Icons.settings_outlined, Icons.settings, labels.settings),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

typedef _SpotlightEntry = ({
  String key,
  String title,
  int? year,
  IconData icon,
  Future<MediaMetadata?> Function() metadata,
  VoidCallback open,
  Future<void> Function() play,
  bool favorite,
  Future<bool> Function()? toggleFavorite,
});

/// Bajamar home carousel: big centred posters, neighbours peeking smaller
/// and dimmed; the one in front tints the whole screen.
class _HomeSpotlight extends StatefulWidget {
  const _HomeSpotlight({
    required this.entries,
    required this.label,
    required this.watchNow,
    required this.myList,
    required this.inMyList,
    required this.onTint,
  });

  final List<_SpotlightEntry> entries;
  final String label;
  final String watchNow;
  final String myList;
  final String inMyList;
  final ValueChanged<Color> onTint;

  @override
  State<_HomeSpotlight> createState() => _HomeSpotlightState();
}

class _HomeSpotlightState extends State<_HomeSpotlight> {
  final _controller = PageController(viewportFraction: 0.5);
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tint());
  }

  @override
  void didUpdateWidget(_HomeSpotlight old) {
    super.didUpdateWidget(old);
    if (_index >= widget.entries.length) _index = 0;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _tint() {
    if (!mounted || widget.entries.isEmpty) return;
    widget.onTint(mareaAmbientTint(context, widget.entries[_index].title));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = widget.entries;
    final entry = entries[_index.clamp(0, entries.length - 1)];
    final posterWidth =
        (MediaQuery.sizeOf(context).width * 0.44).clamp(140.0, 230.0);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Column(
      children: [
        Text(
          widget.label.toUpperCase(),
          style: theme.textTheme.labelMedium?.copyWith(
            letterSpacing: 2,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: posterWidth * 1.5 + 28,
          child: PageView.builder(
            controller: _controller,
            // The coloured glow under each poster may spill past the row.
            clipBehavior: Clip.none,
            itemCount: entries.length,
            onPageChanged: (index) {
              setState(() => _index = index);
              _tint();
            },
            itemBuilder: (context, index) => AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                var page = _index.toDouble();
                if (_controller.hasClients &&
                    _controller.position.haveDimensions) {
                  page = _controller.page ?? page;
                }
                final distance = (page - index).abs().clamp(0.0, 1.0);
                return Opacity(
                  opacity: 1 - distance * 0.55,
                  child: Transform.scale(
                    scale: 1 - distance * 0.18,
                    child: child,
                  ),
                );
              },
              child: _SpotlightPoster(
                entry: entries[index],
                width: posterWidth,
                onTap: index == _index
                    ? entries[index].open
                    : () => _controller.animateToPage(
                          index,
                          duration: reduce
                              ? const Duration(milliseconds: 1)
                              : MareaMotion.duration,
                          curve: Curves.easeOutCubic,
                        ),
              ),
            ),
          ),
        ),
        if (entries.length > 1) ...[
          const SizedBox(height: 4),
          ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < entries.length; i++)
                  AnimatedContainer(
                    duration: MareaMotion.duration,
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    width: i == _index ? 16 : 5,
                    height: 5,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: i == _index
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurface.withValues(alpha: 0.3),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => unawaited(entry.play()),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(widget.watchNow),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                ),
              ),
              if (entry.toggleFavorite != null) const SizedBox(width: 10),
              if (entry.toggleFavorite != null) Expanded(
                child: MareaGlass(
                  borderRadius: BorderRadius.circular(24),
                  child: TextButton.icon(
                    onPressed: () => unawaited(entry.toggleFavorite!()),
                    icon: Icon(entry.favorite
                        ? Icons.favorite
                        : Icons.favorite_border),
                    label: Text(entry.favorite ? widget.inMyList : widget.myList),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      foregroundColor: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SpotlightPoster extends StatelessWidget {
  const _SpotlightPoster({
    required this.entry,
    required this.width,
    required this.onTap,
  });

  final _SpotlightEntry entry;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (_, _, accent) = mareaPosterTone(entry.title);
    return Center(
      child: FutureBuilder<MediaMetadata?>(
        future: entry.metadata(),
        builder: (context, snapshot) {
          final data = snapshot.data;
          final title = data?.title ?? entry.title;
          return Semantics(
            button: true,
            label: title,
            excludeSemantics: true,
            child: GestureDetector(
              onTap: onTap,
              child: Container(
                width: width,
                height: width * 1.5,
                decoration: BoxDecoration(
                  borderRadius: MareaShapes.drop,
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.35),
                      blurRadius: 36,
                      spreadRadius: -6,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: MareaShapes.drop,
                  child: CatalogPoster(
                    path: data?.posterUrl(width: 500),
                    icon: entry.icon,
                    title: title,
                    year: data?.year ?? entry.year,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// iOS-only immersive carousel. Swipe to change the selected title; no
/// automatic audio, timers, metadata writes or changes to playback state.
class _CinematicSpotlight extends StatefulWidget {
  const _CinematicSpotlight({required this.entries, required this.watchNow,
    required this.openSeries, required this.myList, required this.inMyList,
    this.television = false});
  final bool television;
  final List<_SpotlightEntry> entries;
  final String watchNow, openSeries, myList, inMyList;

  @override
  State<_CinematicSpotlight> createState() => _CinematicSpotlightState();
}

class _CinematicSpotlightState extends State<_CinematicSpotlight> {
  int _index = 0;
  final _pages = PageController();
  @override
  void didUpdateWidget(covariant _CinematicSpotlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.entries.length) {
      _index = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients) _pages.jumpToPage(0);
      });
    }
  }
  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Widget _buildTelevision(BuildContext context) {
    final entry = widget.entries[_index.clamp(0, widget.entries.length - 1).toInt()];
    final height = (MediaQuery.sizeOf(context).height * .55).clamp(280.0, 460.0).toDouble();
    return FutureBuilder<MediaMetadata?>(
      future: entry.metadata(),
      builder: (context, snapshot) {
        final data = snapshot.data;
        final title = data?.title ?? entry.title;
        return SizedBox(height: height, child: Stack(fit: StackFit.expand, children: [
          Positioned.fill(left: MediaQuery.sizeOf(context).width * .20,
            child: CatalogPoster(path: data?.backdropUrl(width: 1280) ??
                data?.posterUrl(width: 780), icon: entry.icon, title: title)),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
            colors: [Color(0xFF0D1217), Color(0xF00D1217), Color(0x000D1217)],
            stops: [0, .28, .90],
          ))),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.transparent, Color(0xFF0D1217)],
          ))),
          Positioned(left: 32, bottom: 32, width: MediaQuery.sizeOf(context).width * .46,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 40, height: 1.05,
                  fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text([if ((data?.year ?? entry.year) != null) '${data?.year ?? entry.year}',
                ...?data?.genres.take(2)].join(' · '),
                style: const TextStyle(color: Colors.white70, fontSize: 16)),
              if (data?.overview?.isNotEmpty == true) ...[
                const SizedBox(height: 10),
                Text(data!.overview!, maxLines: 3, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 16)),
              ],
              const SizedBox(height: 18),
              Wrap(spacing: 12, runSpacing: 8, children: [
                MareaFocusHalo(radius: 12, child: FilledButton.icon(
                  onPressed: () => unawaited(entry.play()),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(entry.icon == Icons.tv_rounded ? widget.openSeries : widget.watchNow),
                )),
                MareaFocusHalo(radius: 12, child: OutlinedButton.icon(
                  onPressed: entry.open, icon: const Icon(Icons.info_outline),
                  label: Text(Localizations.localeOf(context).languageCode == 'es' ? 'Más información' : 'More information'),
                )),
                if (entry.toggleFavorite != null) MareaFocusHalo(radius: 12, child: IconButton.outlined(
                  tooltip: entry.favorite ? widget.inMyList : widget.myList,
                  onPressed: () => unawaited(entry.toggleFavorite!()),
                  icon: Icon(entry.favorite ? Icons.check : Icons.add),
                )),
              ]),
            ]),
          ),
          if (widget.entries.length > 1)
            Positioned(right: 32, bottom: 24, child: Row(children: [
              MareaFocusHalo(radius: 20, child: IconButton(
                tooltip: MaterialLocalizations.of(context).previousPageTooltip,
                icon: const Icon(Icons.chevron_left, color: Colors.white),
                onPressed: () => setState(() => _index = (_index + widget.entries.length - 1) % widget.entries.length),
              )),
              Text('${_index + 1} / ${widget.entries.length}', style: const TextStyle(color: Colors.white)),
              MareaFocusHalo(radius: 20, child: IconButton(
                tooltip: MaterialLocalizations.of(context).nextPageTooltip,
                icon: const Icon(Icons.chevron_right, color: Colors.white),
                onPressed: () => setState(() => _index = (_index + 1) % widget.entries.length),
              )),
            ])),
        ]));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.television) return _buildTelevision(context);
    final height = (MediaQuery.sizeOf(context).height * .49).clamp(360.0, 530.0);
    return Column(children: [
      SizedBox(height: height, child: PageView.builder(
        controller: _pages,
        itemCount: widget.entries.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, index) {
          final entry = widget.entries[index];
          return FutureBuilder<MediaMetadata?>(
            future: entry.metadata(),
            builder: (context, snapshot) {
              final data = snapshot.data;
              final title = data?.title ?? entry.title;
              final year = data?.year ?? entry.year;
              return Stack(fit: StackFit.expand, children: [
                CatalogPoster(path: data?.backdropUrl(width: 1280) ??
                    data?.posterUrl(width: 780), icon: entry.icon, title: title),
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0x66000000), Color(0xFA0D1217)],
                  stops: [.12, .48, 1],
                ))),
                Positioned(left: 20, right: 20, bottom: 20,
                  child: Column(mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                      InkWell(onTap: entry.open, child: Text(title, maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white,
                          fontSize: 34, height: 1.05, fontWeight: FontWeight.w800))),
                      const SizedBox(height: 8),
                      Text([if (year != null) '$year', ...?data?.genres.take(2)].join(' · '),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70)),
                      if (data?.overview?.isNotEmpty == true) ...[
                        const SizedBox(height: 8),
                        Text(data!.overview!, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white)),
                      ],
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: MareaColors.coral,
                            foregroundColor: Colors.black, minimumSize: const Size(0, 48)),
                          onPressed: () => unawaited(entry.play()),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(entry.icon == Icons.tv_rounded ? widget.openSeries : widget.watchNow),
                        )),
                        if (entry.toggleFavorite != null) const SizedBox(width: 12),
                        if (entry.toggleFavorite != null) IconButton.outlined(
                          tooltip: entry.favorite ? widget.inMyList : widget.myList,
                          color: Colors.white,
                          onPressed: () => unawaited(entry.toggleFavorite!()),
                          icon: Icon(entry.favorite ? Icons.check : Icons.add),
                        ),
                      ]),
                    ]),
                ),
              ]);
            },
          );
        },
      )),
      const SizedBox(height: 8),
      if (widget.entries.length > 1)
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < widget.entries.length; i++)
            Container(width: i == _index ? 16 : 6, height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(4),
                color: i == _index ? MareaColors.coral : Colors.grey)),
        ]),
      const SizedBox(height: 16),
    ]);
  }
}

class _CinematicCollectionCard extends StatelessWidget {
  const _CinematicCollectionCard({required this.title, required this.metadata,
    required this.onTap});
  final String title;
  final MediaMetadata? metadata;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: Stack(fit: StackFit.expand, children: [
      CatalogPoster(path: metadata?.backdropUrl() ?? metadata?.posterUrl(width: 342),
        icon: Icons.collections_bookmark_outlined, title: title),
      const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [Colors.transparent, Color(0xDD000000)],
      ))),
      Positioned(left: 12, right: 12, bottom: 12, child: Text(title,
        maxLines: 2, overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white, fontSize: 19,
          fontWeight: FontWeight.w700))),
      Material(color: Colors.transparent, child: InkWell(onTap: onTap)),
    ]),
  );
}



/// Artwork and navigation match the weekly popularity list; metadata is
/// requested only when the lazy arrival row is built.
class NewArrivalTile extends StatelessWidget {
  const NewArrivalTile({
    super.key,
    required this.metadata,
    this.initialMetadata,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final Future<MediaMetadata?> metadata;
  final MediaMetadata? initialMetadata;
  final String title, subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FutureBuilder<MediaMetadata?>(
    future: metadata,
    initialData: initialMetadata,
    builder: (context, snapshot) {
      final info = snapshot.data ?? initialMetadata;
      final name = info?.title ?? title;
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(vertical: 6),
        leading: SizedBox(width: 40, height: 60,
          child: ClipRRect(borderRadius: BorderRadius.circular(5),
            child: CatalogPoster(path: info?.posterUrl(width: 185),
              title: name, year: info?.year, icon: icon))),
        title: Text(name),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
    },
  );
}
