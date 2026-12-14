import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../catalog/catalog_widgets.dart';
import '../l10n/app_localizations.dart';
import '../metadata/metadata_service.dart';
import '../player/player_launcher.dart';
import 'local_library.dart';

/// "NZB kitaplığım": kitaplık klasöründeki (ve Windows/Linux'ta eklenen
/// klasörlerdeki) NZB'leri afiş ızgarası olarak gösterir; dokununca oynatır.
class LocalLibraryScreen extends StatefulWidget {
  const LocalLibraryScreen({
    super.key,
    required this.onPlay,
    this.store,
    this.metadata,
  });

  final Future<void> Function(String nzbPath) onPlay;

  /// Testler için; null ise varsayılanlar kullanılır.
  final LocalLibraryStore? store;
  final MetadataService? metadata;

  @override
  State<LocalLibraryScreen> createState() => _LocalLibraryScreenState();
}

enum _LibrarySort { nameAsc, nameDesc, yearDesc, yearAsc, rating }

class _LocalLibraryScreenState extends State<LocalLibraryScreen> {
  late final LocalLibraryStore _store = widget.store ?? LocalLibraryStore();
  late final MetadataService _metadata = widget.metadata ?? MetadataService();
  final Map<String, Future<MediaMetadata?>> _meta = {};
  List<LocalLibraryItem> _movies = const [];
  List<LocalSeries> _series = const [];
  bool _loading = true;
  bool _busy = false;
  bool _postersAvailable = true;
  final _searchController = TextEditingController();
  final Map<String, MediaMetadata> _resolved = {};
  Timer? _metadataRefresh;
  int _generation = 0;
  bool _indexing = false;
  String _query = '';
  _LibrarySort _sort = _LibrarySort.nameAsc;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  String _label(String es, String en) => _spanish ? es : en;

  String _normalizeTitle(String value) {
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
      _metadataRefresh ??= Timer(const Duration(milliseconds: 200), () {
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
    unawaited(_reload());
  }

  @override
  void dispose() {
    // Yalnızca kendi oluşturduğumuz servisi kapatırız.
    _generation++;
    _metadataRefresh?.cancel();
    _searchController.dispose();
    if (widget.metadata == null) _metadata.dispose();
    super.dispose();
  }

  /// Klasörleri yeniden tarar; TMDB anahtarı Ayarlar'da yeni girilmiş
  /// olabileceğinden ayarlar da yeniden okunur ve afişler yeniden sorulur.
  Future<void> _reload() async {
    final generation = ++_generation;
    _metadataRefresh?.cancel();
    _metadataRefresh = null;
    if (mounted) setState(() {
      _loading = true;
      _indexing = false;
    });
    List<LocalLibraryItem> items;
    try {
      items = await _store.scan();
    } catch (_) {
      items = const [];
    }
    var postersAvailable = false;
    try {
      await _metadata.ensureReady();
      await _metadata.reloadSettings();
      postersAvailable = _metadata.isActive;
    } catch (_) {
      // Ayarlar okunamazsa afişsiz devam edilir.
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _meta.clear();
      _resolved.clear();
      _movies = items.where((i) => !i.isEpisode).toList();
      _series = groupSeries(items);
      _loading = false;
      _postersAvailable = postersAvailable;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _generation) {
        unawaited(_indexMetadata(generation));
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
    if (_busy) return;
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
    if (_busy || _loading) return;
    setState(() => _busy = true);
    try {
      final count = await _store.cleanDuplicates();
      if (!mounted) return;
      if (count == 0) {
        _showMessage(_label('No hay duplicados idénticos.', 'No identical duplicates.'));
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_label('Limpiar duplicados', 'Clean duplicates')),
          content: Text(_label(
            'Se encontraron $count copias idénticas. Se conservará una copia y las versiones distintas. ¿Eliminar las copias?',
            'Found $count identical copies. One copy and distinct versions will be kept. Delete duplicates?')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_label('Cancelar', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_label('Eliminar duplicados', 'Delete duplicates'))),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final removed = await _store.cleanDuplicates(preview: false);
      if (!mounted) return;
      _showMessage(_label('Duplicados eliminados: $removed', 'Duplicates removed: $removed'));
      await _reload();
    } catch (error) {
      if (!mounted) return;
      _showMessage(_label('No se pudo completar la limpieza: $error', 'Cleanup failed: $error'));
      await _reload();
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
        await _store.remove(item);
        await _reload();
        return true;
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
    final showTabs = !_loading && hasItems;
    return DefaultTabController(
      length: 2,
      // İçerik yalnızca dizilerse doğrudan Diziler sekmesi açılsın.
      initialIndex: _movies.isEmpty && _series.isNotEmpty ? 1 : 0,
      key: ValueKey(_movies.isEmpty && _series.isNotEmpty),
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.libraryCardTitle),
          actions: [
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
              tooltip: _label('Limpiar duplicados', 'Clean duplicates'),
              icon: const Icon(Icons.cleaning_services_outlined),
              onPressed: _busy || _loading ? null : _cleanDuplicates,
            ),
            IconButton(
              tooltip: l10n.libraryRefresh,
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loading || _busy ? null : _reload,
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
        body: _buildBody(context, l10n, canImport),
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
    final groups = _movieGroups();
    final movies = groups.values.where((versions) => versions.any((item) =>
        _matches(_movieKey(item), item.title))).map((versions) => versions.first).toList()
      ..sort((a, b) => _compare(_movieKey(a), a.title, a.year,
          _movieKey(b), b.title, b.year));
    final seriesItems = _series.where((series) =>
        _matches(_seriesKey(series), _seriesTitle(series))).toList()
      ..sort((a, b) => _compare(_seriesKey(a), _seriesTitle(a), null,
          _seriesKey(b), _seriesTitle(b), null));
    final emptyText = _query.trim().isEmpty
        ? l10n.libraryTabEmpty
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
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 2 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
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
            child: CatalogPoster(path: info?.posterUrl(width: 500), icon: icon),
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

class _MovieDetailsScreen extends StatelessWidget {
  const _MovieDetailsScreen({required this.item, required this.metadata, required this.versions, required this.onPlay});
  final LocalLibraryItem item;
  final Future<MediaMetadata?> metadata;
  final List<LocalLibraryItem> versions;
  final Future<void> Function(LocalLibraryItem) onPlay;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MediaMetadata?>(
      future: metadata,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final title = data?.title ?? item.title;
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: ListView(padding: const EdgeInsets.all(20), children: [
            if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator(),
            _MediaDetailsHeader(data: data, title: title,
              fallbackYear: item.year, icon: Icons.movie_outlined),
            const SizedBox(height: 24),
            if (versions.length == 1)
              FilledButton.icon(onPressed: () => onPlay(item),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(AppLocalizations.of(context).play))
            else ...[
              Text(_detailLabel(context, 'Seleccionar versión', 'Select version'),
                  style: Theme.of(context).textTheme.titleLarge),
              for (final version in versions)
                ListTile(
                  leading: const Icon(Icons.movie_outlined),
                  title: Text(_versionLabel(context, version)),
                  subtitle: Text(version.releaseName),
                  trailing: const Icon(Icons.play_arrow_rounded),
                  onTap: () => onPlay(version),
                ),
            ],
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
  });

  final LocalSeries series;
  final Future<MediaMetadata?> metadata;
  final Future<void> Function(LocalLibraryItem item) onPlay;
  final Future<bool> Function(LocalLibraryItem item) onActions;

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
                  for (final version in versions)
                    ListTile(title: Text(_versionLabel(sheetContext, version)),
                      subtitle: Text(version.releaseName),
                      onTap: () => Navigator.pop(sheetContext, version)),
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
