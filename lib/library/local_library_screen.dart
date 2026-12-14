import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../catalog/catalog_widgets.dart';
import '../l10n/app_localizations.dart';
import '../metadata/metadata_service.dart';
import '../player/player_launcher.dart';
import '../player/playback_history.dart';
import '../theme/marea_theme.dart';
import 'local_library.dart';

/// "NZB kitaplığım": kitaplık klasöründeki (ve Windows/Linux'ta eklenen
/// klasörlerdeki) NZB'leri afiş ızgarası olarak gösterir; dokununca oynatır.
class LocalLibraryScreen extends StatefulWidget {
  const LocalLibraryScreen({
    super.key,
    required this.onPlay,
    this.store,
    this.metadata,
    this.catalogHome = false,
    this.managementOnly = false,
    this.onSettings,
    this.historyContent,
  });

  final Future<void> Function(String nzbPath) onPlay;

  /// Testler için; null ise varsayılanlar kullanılır.
  final LocalLibraryStore? store;
  final MetadataService? metadata;
  final bool catalogHome;
  final bool managementOnly;
  final Future<void> Function()? onSettings;
  final Widget? historyContent;

  @override
  State<LocalLibraryScreen> createState() => _LocalLibraryScreenState();
}

enum _LibrarySort { nameAsc, nameDesc, yearDesc, yearAsc, rating }

class _LocalLibraryScreenState extends State<LocalLibraryScreen>
    with WidgetsBindingObserver {
  late final LocalLibraryStore _store = widget.store ?? LocalLibraryStore.shared;
  late final MetadataService _metadata = widget.metadata ?? MetadataService.shared;
  final Map<String, Future<MediaMetadata?>> _meta = {};
  List<LocalLibraryItem> _movies = const [];
  List<LocalSeries> _series = const [];
  bool _loading = true;
  bool _refreshing = false;
  bool _busy = false;
  bool _postersAvailable = true;
  final _searchController = TextEditingController();
  final Map<String, MediaMetadata> _resolved = {};
  Timer? _metadataRefresh;
  int _generation = 0;
  bool _indexing = false;
  String _query = '';
  _LibrarySort _sort = _LibrarySort.nameAsc;
  int _destination = 0;
  Set<String> _favorites = <String>{};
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
  })? _viewCache;
  Object? _groupsCacheKey;
  Map<String, List<LocalLibraryItem>>? _groupsCache;

  String _movieFavorite(LocalLibraryItem item) => 'favorite:${_movieGroupKey(item)}';
  String _seriesFavorite(LocalSeries series) => 'favorite:series:${series.key}';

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
    await _store.saveFavorites(next);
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
      if (mounted) await _reload();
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

  // Resolve the complete catalog, not just visible cards, so search and sort
  // can use the same official titles as the posters.
  Future<void> _indexMetadata(int generation) async {
    if (!mounted || generation != _generation || !_postersAvailable) return;
    final movies = List<LocalLibraryItem>.of(_movies);
    final series = List<LocalSeries>.of(_series);
    final jobs = <Future<MediaMetadata?> Function()>[
      for (final item in movies) () => _movieMeta(item),
      for (final item in series) () => _seriesMeta(item),
    ];
    setState(() => _indexing = jobs.isNotEmpty);
    var next = 0;
    Future<void> worker() async {
      while (mounted && generation == _generation && next < jobs.length) {
        final job = jobs[next++];
        await job();
      }
    }
    await Future.wait(List.generate(3, (_) => worker()));
    if (mounted && generation == _generation) {
      setState(() => _indexing = false);
    }
  }

  Future<MediaMetadata?> _trackMetadata(
      String key, Future<MediaMetadata?> Function() load) async {
    final generation = _generation;
    final result = await load();
    if (mounted && generation == _generation && result != null) {
      _resolved[key] = result;
      _resolvedVersion++;
      // Large catalogs re-sort on every refresh tick; batch results longer.
      final tick = _movies.length + _series.length > 3000 ? 1200 : 200;
      _metadataRefresh ??= Timer(Duration(milliseconds: tick), () {
        _metadataRefresh = null;
        if (mounted && generation == _generation) setState(() {});
      });
    }
    return result;
  }

  Widget _libraryControls(int movieCount, int seriesCount) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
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
          if (_query.trim().isNotEmpty)
            Text(_label('$movieCount películas · $seriesCount series',
                '$movieCount movies · $seriesCount series')),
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
    if (widget.catalogHome && _store.supportsSyncFolder) {
      _syncTimer = Timer.periodic(const Duration(seconds: 30),
          (_) => unawaited(_pollFolder()));
    }
    unawaited(_reload());
  }

  @override
  void dispose() {
    // Yalnızca kendi oluşturduğumuz servisi kapatırız.
    WidgetsBinding.instance.removeObserver(this);
    _syncTimer?.cancel();
    _generation++;
    _metadataRefresh?.cancel();
    _searchController.dispose();
    // The shared MetadataService outlives this screen; never dispose it.
    super.dispose();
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
      final cached = await _store.loadSnapshot();
      if (mounted && cached.isNotEmpty && _movies.isEmpty && _series.isEmpty) {
        setState(() {
          _movies = cached.where((i) => !i.isEpisode).toList();
          _series = groupSeries(cached);
          _loading = false;
        });
      }
    }
    _metadataRefresh?.cancel();
    _metadataRefresh = null;
    if (mounted) {
      setState(() {
      _loading = _movies.isEmpty && _series.isEmpty;
      _indexing = false;
    });
    }
    List<LocalLibraryItem> items;
    var favorites = _favorites;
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
    if (_reloadPending && mounted) {
      _reloadPending = false;
      unawaited(_reload());
      return;
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _syncSignature = signature;
      _favorites = favorites;
      _resolvedVersion++;
      final previous = {for (final item in _movies) item.nzbPath: item.releaseName};
      final valid = <String>{
        for (final item in items)
          if (!item.isEpisode && previous[item.nzbPath] == item.releaseName) _movieKey(item),
        for (final series in groupSeries(items)) _seriesKey(series),
      };
      if (!postersAvailable || _openingSettings) {
        _resolved.clear();
      } else {
        _resolved.removeWhere((key, _) => !valid.contains(key));
      }
      _meta.clear();
      for (final entry in _resolved.entries) {
        _meta[entry.key] = Future<MediaMetadata?>.value(entry.value);
      }
      _movies = items.where((i) => !i.isEpisode).toList();
      _series = groupSeries(items);
      _loading = false;
      _postersAvailable = postersAvailable;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _generation) {
        if (!widget.managementOnly) unawaited(_indexMetadata(generation));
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
    return id == null ? _movieKey(item) : 'tmdb:$id';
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
          onActions: _showActions,
          favorite: _favorites.contains(_seriesFavorite(series)),
          onFavorite: () => _toggleFavorite(_seriesFavorite(series)),
        ),
      ),
    );
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final canImport = PlayerLauncher.supportsFileSelection;
    final hasItems = _movies.isNotEmpty || _series.isNotEmpty;

    final showTabs = !_loading && hasItems && _destination != 1;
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
          if (_store.supportsSyncFolder) ListTile(
            leading: const Icon(Icons.folder_open_outlined),
            title: Text(_label('Carpeta sincronizada', 'Synced folder')),
            subtitle: Text(_label(
              'Archivos > En mi iPhone > Marea > NZB. Incluye subcarpetas. No se eliminan archivos originales.',
              'Files > On My iPhone > Marea > NZB. Includes subfolders. Source files are not deleted.')),
          ),
          ListTile(
            leading: const Icon(Icons.refresh_rounded),
            title: Text(_label('Actualizar biblioteca', 'Refresh library')),
            onTap: _busy || _loading || _refreshing ? null : _reload,
          ),
          ListTile(
            leading: const Icon(Icons.cleaning_services_outlined),
            title: Text(_label('Limpieza inteligente', 'Smart cleanup')),
            subtitle: Text(_label('Analiza toda la biblioteca: copias verificadas y probables.', 'Scan the entire library for verified and probable copies.')),
            onTap: _busy || _loading ? null : _cleanDuplicates,
          ),
          ListTile(
            leading: const Icon(Icons.restore_from_trash_outlined),
            title: Text(_label('Papelera de limpieza', 'Cleanup trash')),
            subtitle: Text(_label('Recuperar todas las copias retiradas.', 'Recover all removed copies.')),
            onTap: _busy || _loading ? null : _restoreCleanupTrash,
          ),
          Text(_label('${_movieGroups().length} películas · ${_series.length} series',
            '${_movieGroups().length} movies · ${_series.length} series')),
        ]),
      );
    }
    return DefaultTabController(
      length: 2,
      // İçerik yalnızca dizilerse doğrudan Diziler sekmesi açılsın.
      initialIndex: _movies.isEmpty && _series.isNotEmpty ? 1 : 0,
      key: ValueKey(_movies.isEmpty && _series.isNotEmpty),
      child: Scaffold(
        appBar: AppBar(
          title: widget.catalogHome && _destination == 0
              ? const MareaLockup()
              : Text(widget.catalogHome
                  ? (_destination == 1
                      ? _label('Seguir viendo', 'Continue watching')
                      : _label('Mi lista', 'My list'))
                  : l10n.libraryCardTitle),
          actions: [
            if (!widget.catalogHome) ...[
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
            IconButton(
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
              onPressed: _loading || _busy || _refreshing ? null : _reload,
            ),
          ],
          bottom: showTabs
              ? TabBar(
                  tabs: [
                    Tab(text: '${l10n.libraryMovies} (${_movieGroups().length})'),
                    Tab(text: '${l10n.librarySeries} (${_series.length})'),
                  ],
                )
              : null,
        ),
        body: widget.catalogHome && _destination == 1
            ? widget.historyContent ?? const SizedBox.shrink()
            : _buildBody(context, l10n, canImport && !widget.catalogHome),
        bottomNavigationBar: widget.catalogHome ? NavigationBar(
          selectedIndex: _destination,
          onDestinationSelected: (index) {
            if (index == 3) {
              if (!_busy && !_loading) unawaited(_openSettings());
              return;
            }
            if (_destination == index) return;
            _searchController.clear();
            setState(() {
              _destination = index;
              _query = '';
            });
          },
          destinations: [
            NavigationDestination(icon: const Icon(Icons.video_library_outlined),
                selectedIcon: const Icon(Icons.video_library_rounded),
                label: _label('Catálogo', 'Catalog')),
            NavigationDestination(icon: const Icon(Icons.play_circle_outline),
                label: _label('Seguir viendo', 'Continue')),
            NavigationDestination(icon: const Icon(Icons.favorite_border),
                selectedIcon: const Icon(Icons.favorite),
                label: _label('Mi lista', 'My list')),
            NavigationDestination(icon: const Icon(Icons.settings_outlined),
                label: _label('Ajustes', 'Settings')),
          ],
        ) : null,
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppLocalizations l10n,
    bool canImport,
  ) {
    final theme = Theme.of(context);
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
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
                l10n.libraryEmptyHint,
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
    final emptyText = _query.trim().isEmpty
        ? (_destination == 2 ? _label('No hay favoritos todavía.', 'No favorites yet.') : l10n.libraryTabEmpty)
        : _label('No se encontraron resultados', 'No results found');
    return Column(
      children: [
        _libraryControls(movies.length, seriesItems.length),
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
            children: [
              _grid(
                count: movies.length,
                emptyText: emptyText,
                builder: (index) {
                  final item = movies[index];
                  final versions = groups[_movieGroupKey(item)]!;
                  return _PosterTile(
                    key: ValueKey(_movieKey(item)),
                    metadata: _movieMeta(item),
                    fallbackTitle: item.title,
                    subtitle: versions.length > 1
                        ? _label('${versions.length} versiones', '${versions.length} versions')
                        : (_resolved[_movieKey(item)]?.year ?? item.year)?.toString(),
                    icon: Icons.movie_outlined,
                    onTap: () => _openMovie(item, versions),
                    onLongPress: versions.length == 1 ? () => _showActions(item) : null,
                  );
                },
              ),
              _grid(
                count: seriesItems.length,
                emptyText: emptyText,
                builder: (index) {
                  final series = seriesItems[index];
                  return _PosterTile(
                    key: ValueKey(_seriesKey(series)),
                    metadata: _seriesMeta(series),
                    fallbackTitle: series.title.isNotEmpty
                        ? series.title
                        : 'TMDB ${series.tmdbId ?? ''}',
                    subtitle: l10n.libraryEpisodes('${series.episodes.length}'),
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

  /// Filtered + sorted catalog, recomputed only when an input changes
  /// (items, resolved metadata, query, sort, tab, favorites) instead of on
  /// every rebuild (metadata ticks, focus, snackbars...).
  ({
    Map<String, List<LocalLibraryItem>> groups,
    List<LocalLibraryItem> movies,
    List<LocalSeries> series,
  }) _view() {
    final key = (_movies, _series, _resolvedVersion, _query, _sort, _destination, _favorites);
    final cached = _viewCache;
    if (cached != null && _viewCacheKey == key) return cached;
    final groups = _movieGroups();
    final movies = groups.values.where((versions) =>
        (_destination != 2 || versions.any(_isMovieFavorite)) &&
        versions.any((item) => _matches(_movieKey(item), item.title)))
        .map((versions) => versions.first).toList()
      ..sort((a, b) => _compare(_movieKey(a), a.title, a.year,
          _movieKey(b), b.title, b.year));
    final seriesItems = _series.where((series) =>
        (_destination != 2 || _favorites.contains(_seriesFavorite(series))) &&
        _matches(_seriesKey(series), _seriesTitle(series))).toList()
      ..sort((a, b) => _compare(_seriesKey(a), _seriesTitle(a), null,
          _seriesKey(b), _seriesTitle(b), null));
    _viewCacheKey = key;
    return _viewCache = (groups: groups, movies: movies, series: seriesItems);
  }

  Widget _grid({
    required int count,
    required String emptyText,
    required Widget Function(int index) builder,
  }) {
    return RefreshIndicator(
      onRefresh: _reload,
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
  });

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
        return InkWell(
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
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

// Shared detail view: use available metadata without inventing fields.
String _detailLabel(BuildContext context, String es, String en) =>
    Localizations.localeOf(context).languageCode == 'es' ? es : en;

class _MediaDetailsHeader extends StatelessWidget {
  const _MediaDetailsHeader({required this.data, required this.title,
    required this.icon, this.fallbackYear});

  final MediaMetadata? data;
  final String title;
  final IconData icon;
  final int? fallbackYear;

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 210),
          child: AspectRatio(aspectRatio: 2 / 3, child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: info?.posterUrl(width: 500) == null
                ? CatalogPoster(path: null, icon: icon)
                : Image.network(info!.posterUrl(width: 500)!, fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => CatalogPoster(path: null, icon: icon)),
          )),
        )),
        const SizedBox(height: 20),
        Text(title, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final fact in facts) Chip(label: Text(fact)),
          ]),
        ],
        if (info != null && info.genres.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(info.genres.join(' · '), style: theme.textTheme.bodyMedium),
        ],
        const SizedBox(height: 20),
        Text(_detailLabel(context, 'Sinopsis', 'Overview'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(info?.overview ?? _detailLabel(context, 'Sinopsis no disponible.', 'Overview unavailable.')),
        if (info?.director != null) ...[
          const SizedBox(height: 16),
          Text(_detailLabel(context, 'Dirección', 'Director'), style: theme.textTheme.titleMedium),
          Text(info!.director!),
        ],
        if (info != null && info.cast.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(_detailLabel(context, 'Reparto', 'Cast'), style: theme.textTheme.titleMedium),
          Text(info.cast.join(' · ')),
        ],
      ],
    );
  }
}

// Labels are inferred from the release name, not from playback inspection.
String _versionLabel(BuildContext context, LocalLibraryItem item) {
  final name = item.releaseName.toLowerCase();
  final labels = <String>[
    if (RegExp(r'\b(2160p|4k|uhd)\b').hasMatch(name)) '4K UHD'
    else if (RegExp(r'\b1080[pi]\b').hasMatch(name)) '1080p'
    else if (RegExp(r'\b720p\b').hasMatch(name)) '720p'
    else if (RegExp(r'\b(480p|576p)\b').hasMatch(name)) 'SD'
    else _detailLabel(context, 'Calidad desconocida', 'Unknown quality'),
    if (RegExp(r'\b(dv|dovi|dolby[ ._-]?vision)\b').hasMatch(name)) 'Dolby Vision',
    if (RegExp(r'\bhdr10(?:\+|plus)').hasMatch(name)) 'HDR10+'
    else if (RegExp(r'\bhdr10\b').hasMatch(name)) 'HDR10'
    else if (RegExp(r'\bhdr\b').hasMatch(name)) 'HDR',
    if (RegExp(r'\bsdr\b').hasMatch(name)) 'SDR',
    if (RegExp(r'\b(hevc|[xh][ ._-]?265)\b').hasMatch(name)) 'HEVC'
    else if (RegExp(r'\b(avc|[xh][ ._-]?264)\b').hasMatch(name)) 'H.264',
  ];
  return labels.join(' · ');
}

// Group only exact release names for display, never for deletion.
List<List<LocalLibraryItem>> _versionGroups(List<LocalLibraryItem> items) {
  final groups = <String, List<LocalLibraryItem>>{};
  for (final item in items) {
    groups.putIfAbsent(item.releaseName, () => []).add(item);
  }
  return groups.values.toList();
}

String _versionFacts(BuildContext context, LocalLibraryItem item) {
  final name = item.releaseName;
  final size = RegExp(r'\((\d+(?:[.,]\d+)?)\s*(G(?:B|iB)?|M(?:B|iB)?)\)', caseSensitive: false).firstMatch(name);
  final langs = <String>[];
  final es = Localizations.localeOf(context).languageCode == 'es';
  const codes = {'spa': ['Español','Spanish'], 'eng': ['Inglés','English'], 'fre': ['Francés','French'], 'fra': ['Francés','French'], 'ger': ['Alemán','German'], 'deu': ['Alemán','German'], 'ita': ['Italiano','Italian'], 'jpn': ['Japonés','Japanese']};
  for (final match in RegExp(r'\[([^\]]+)\]').allMatches(name)) {
    final parts = match.group(1)!.toLowerCase().split(',').map((e) => e.trim()).toList();
    if (parts.every(codes.containsKey)) {
      for (final code in parts) { final label = codes[code]![es ? 0 : 1]; if (!langs.contains(label)) langs.add(label); }
    }
  }
  final audio = RegExp(r'\[(EAC3|AC3|AAC|DTS|TRUEHD|FLAC)(?:[^\]]*)\]', caseSensitive: false).firstMatch(name);
  final channels = RegExp(r'\[(\d+)ch', caseSensitive: false).firstMatch(name);
  return [if (size != null) '${size.group(1)} ${size.group(2)!.toUpperCase().startsWith('G') ? 'GB' : 'MB'}',
    ...langs, if (audio != null) audio.group(1)!.toUpperCase(),
    if (channels != null) (channels.group(1) == '6' ? '5.1' : '${channels.group(1)} ch')].join(' · ');
}

class _VersionTile extends StatelessWidget {
  const _VersionTile({required this.item, this.onPlay, this.onRemove});
  final LocalLibraryItem item;
  final VoidCallback? onPlay;
  final VoidCallback? onRemove;
  @override
  Widget build(BuildContext context) {
    final facts = _versionFacts(context, item);
    return Padding(padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(_versionLabel(context, item), style: Theme.of(context).textTheme.titleMedium),
      if (facts.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(facts)),
      Row(children: [Expanded(child: FilledButton.icon(onPressed: onPlay,
        icon: const Icon(Icons.play_arrow_rounded), label: Text(AppLocalizations.of(context).play))),
        IconButton(icon: const Icon(Icons.info_outline), tooltip: _detailLabel(context, 'Información técnica', 'Technical details'),
          onPressed: () => showDialog<void>(context: context, builder: (ctx) => AlertDialog(
            title: Text(_detailLabel(context, 'Información técnica', 'Technical details')),
            content: SingleChildScrollView(child: SelectableText('${item.releaseName}\n\n${item.nzbPath}')),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],))),
        if (onRemove != null) IconButton(onPressed: onRemove, icon: const Icon(Icons.delete_outline),
          tooltip: _detailLabel(context, 'Eliminar esta copia', 'Delete this copy'))]),
      ]));
  }
}

class _FavoriteButton extends StatefulWidget {
  const _FavoriteButton({required this.selected, required this.onToggle});
  final bool selected;
  final Future<bool> Function() onToggle;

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
  Widget build(BuildContext context) => OutlinedButton.icon(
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
    required this.favorite, required this.onFavorite});
  final LocalLibraryItem item;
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

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MediaMetadata?>(
      future: widget.metadata,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final title = data?.title ?? widget.item.title;
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: ListView(padding: const EdgeInsets.all(20), children: [
            if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator(),
            _MediaDetailsHeader(data: data, title: title,
                fallbackYear: widget.item.year, icon: Icons.movie_outlined),
            const SizedBox(height: 16),
            _FavoriteButton(selected: widget.favorite, onToggle: widget.onFavorite),
            const SizedBox(height: 24),
            Text(_detailLabel(context, 'Versiones disponibles', 'Available versions'),
                style: Theme.of(context).textTheme.titleLarge),
            for (final copies in _versionGroups(_versions))
              Card(child: Column(children: [
                _VersionTile(item: copies.first, onPlay: _removing ? null : () => widget.onPlay(copies.first),
                  onRemove: copies.first.imported && !_removing ? () => _remove(copies.first) : null),
                if (copies.length > 1) ExpansionTile(
                  title: Text(_detailLabel(context, '${copies.length - 1} copias alternativas', '${copies.length - 1} alternative copies')),
                  subtitle: Text(_detailLabel(context, 'Mismos datos técnicos; contenido no verificado', 'Same technical labels; content not verified')),
                  children: [for (final copy in copies.skip(1))
                    _VersionTile(item: copy, onPlay: _removing ? null : () => widget.onPlay(copy),
                      onRemove: copy.imported && !_removing ? () => _remove(copy) : null)],
                ),
              ])),
            const SizedBox(height: 20),
          ]),
        );
      },
    );
  }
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
  });

  final LocalSeries series;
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final rows = <Widget>[];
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
      rows.add(
        ListTile(
          leading: CircleAvatar(child: Text('${item.episode}')),
          title: Text(item.episodeTitle ?? code),
          subtitle: Text(versions.length == 1 ? code : '$code · ${versions.length} ${_detailLabel(context, 'versiones', 'versions')}'),
          trailing: const Icon(Icons.play_arrow_rounded),
          onTap: () async {
            if (versions.length == 1) {
              await widget.onPlay(item);
              return;
            }
            final selected = await showModalBottomSheet<LocalLibraryItem>(
              context: context,
              showDragHandle: true,
              builder: (sheetContext) => SafeArea(child: ListView(
                shrinkWrap: true,
                children: [
                  for (final copies in _versionGroups(versions)) ...[
                    _VersionTile(item: copies.first, onPlay: () => Navigator.pop(sheetContext, copies.first),
                      onRemove: copies.first.imported ? () async { Navigator.pop(sheetContext); if (mounted) await _actions(copies.first); } : null),
                    if (copies.length > 1) ExpansionTile(
                      title: Text(_detailLabel(sheetContext, '${copies.length - 1} copias alternativas', '${copies.length - 1} alternative copies')),
                      children: [for (final copy in copies.skip(1))
                        _VersionTile(item: copy, onPlay: () => Navigator.pop(sheetContext, copy),
                          onRemove: copy.imported ? () async { Navigator.pop(sheetContext); if (mounted) await _actions(copy); } : null)],
                    ),
                  ],
                ],
              )),
            );
            if (mounted && selected != null) await widget.onPlay(selected);
          },
          onLongPress: versions.length == 1 ? () => _actions(item) : null,
        ),
      );
    }
    return FutureBuilder<MediaMetadata?>(
      future: widget.metadata,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final title =
            data?.title ??
            (widget.series.title.isNotEmpty
                ? widget.series.title
                : 'TMDB ${widget.series.tmdbId ?? ''}');
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator(),
              Padding(
                padding: const EdgeInsets.all(20),
                child: _MediaDetailsHeader(data: data, title: title, icon: Icons.tv_rounded),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _FavoriteButton(selected: widget.favorite, onToggle: widget.onFavorite),
                  const SizedBox(height: 16),
                  Text(l10n.libraryEpisodes('${episodeGroups.length}'), style: theme.textTheme.titleMedium),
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
              ),
              ...rows,
            ],
          ),
        );
      },
    );
  }
}
