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

class _LocalLibraryScreenState extends State<LocalLibraryScreen> {
  late final LocalLibraryStore _store = widget.store ?? LocalLibraryStore();
  late final MetadataService _metadata = widget.metadata ?? MetadataService();
  final Map<String, Future<MediaMetadata?>> _meta = {};
  List<LocalLibraryItem> _movies = const [];
  List<LocalSeries> _series = const [];
  bool _loading = true;
  bool _busy = false;
  bool _postersAvailable = true;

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
    if (widget.metadata == null) _metadata.dispose();
    super.dispose();
  }

  /// Klasörleri yeniden tarar; TMDB anahtarı Ayarlar'da yeni girilmiş
  /// olabileceğinden ayarlar da yeniden okunur ve afişler yeniden sorulur.
  Future<void> _reload() async {
    if (mounted) setState(() => _loading = true);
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
    if (!mounted) return;
    setState(() {
      _meta.clear();
      _movies = items.where((i) => !i.isEpisode).toList();
      _series = groupSeries(items);
      _loading = false;
      _postersAvailable = postersAvailable;
    });
  }

  String get _language => Localizations.localeOf(context).toLanguageTag();

  Future<MediaMetadata?> _movieMeta(LocalLibraryItem item) {
    if (!_postersAvailable) return Future.value();
    final language = _language;
    return _meta.putIfAbsent('movie:${item.nzbPath}', () async {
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
    });
  }

  Future<MediaMetadata?> _seriesMeta(LocalSeries series) {
    if (!_postersAvailable) return Future.value();
    final language = _language;
    return _meta.putIfAbsent('series:${series.key}', () async {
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
    });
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
      _showMessage(AppLocalizations.of(context).libraryImported('$count'));
      await _reload();
    } catch (error) {
      if (!mounted) return;
      _showMessage(AppLocalizations.of(context).errorOpenNzb('$error'));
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
              tooltip: l10n.libraryRefresh,
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loading ? null : _reload,
            ),
          ],
          bottom: showTabs
              ? TabBar(
                  tabs: [
                    Tab(text: '${l10n.libraryMovies} (${_movies.length})'),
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
    return Column(
      children: [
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
                count: _movies.length,
                emptyText: l10n.libraryTabEmpty,
                builder: (index) {
                  final item = _movies[index];
                  return _PosterTile(
                    metadata: _movieMeta(item),
                    fallbackTitle: item.title,
                    subtitle: item.year?.toString(),
                    icon: Icons.movie_outlined,
                    onTap: () => _play(item),
                    onLongPress: () => _showActions(item),
                  );
                },
              ),
              _grid(
                count: _series.length,
                emptyText: l10n.libraryTabEmpty,
                builder: (index) {
                  final series = _series[index];
                  return _PosterTile(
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

  Future<void> _actions(LocalLibraryItem item) async {
    final removed = await widget.onActions(item);
    if (!removed || !mounted) return;
    setState(() {
      _episodes = _episodes.where((e) => e.nzbPath != item.nzbPath).toList();
    });
    if (_episodes.isEmpty) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final rows = <Widget>[];
    int? season;
    for (final item in _episodes) {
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
          subtitle: Text(code),
          trailing: const Icon(Icons.play_arrow_rounded),
          onTap: () => widget.onPlay(item),
          onLongPress: () => _actions(item),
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
              if (data != null &&
                  (data.posterPath != null || data.overview != null))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 100,
                        child: AspectRatio(
                          aspectRatio: 2 / 3,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: CatalogPoster(
                              path: data.posterUrl(width: 342),
                              icon: Icons.tv_rounded,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          data.overview ?? '',
                          maxLines: 8,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ...rows,
            ],
          ),
        );
      },
    );
  }
}
