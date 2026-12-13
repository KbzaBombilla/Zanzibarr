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
  final Map<String, Future<String?>> _posters = {};
  List<LocalLibraryItem> _items = const [];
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
      postersAvailable = _metadata.isActive;
    } catch (_) {
      // Ayarlar okunamazsa afişsiz devam edilir.
    }
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
      _postersAvailable = postersAvailable;
    });
  }

  Future<String?> _posterFor(LocalLibraryItem item) {
    return _posters.putIfAbsent(item.nzbPath, () async {
      try {
        final data = await _metadata.lookup(
          releaseTitle: item.releaseName,
          year: item.year,
        );
        return data?.posterUrl(width: 342);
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

  Future<void> _showActions(LocalLibraryItem item) async {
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
    if (!mounted || action == null) return;
    switch (action) {
      case 'play':
        await _play(item);
      case 'remove':
        await _store.remove(item);
        _posters.remove(item.nzbPath);
        await _reload();
      case 'folder':
        await _store.removeFolder(item.folder!);
        await _reload();
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final canImport = PlayerLauncher.supportsFileSelection;
    return Scaffold(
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
      ),
      body: _buildBody(context, l10n, canImport),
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
    if (_items.isEmpty) {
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
          child: RefreshIndicator(
            onRefresh: _reload,
            child: GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 170,
                mainAxisSpacing: 16,
                crossAxisSpacing: 12,
                childAspectRatio: 0.5,
              ),
              itemCount: _items.length,
              itemBuilder: (context, index) {
                final item = _items[index];
                return _LibraryTile(
                  item: item,
                  poster: _postersAvailable
                      ? _posterFor(item)
                      : Future<String?>.value(),
                  onTap: () => _play(item),
                  onLongPress: () => _showActions(item),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _LibraryTile extends StatelessWidget {
  const _LibraryTile({
    required this.item,
    required this.poster,
    required this.onTap,
    required this.onLongPress,
  });

  final LocalLibraryItem item;
  final Future<String?> poster;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
              child: FutureBuilder<String?>(
                future: poster,
                builder: (context, snapshot) => CatalogPoster(
                  path: snapshot.data,
                  icon: Icons.movie_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (item.year != null)
            Text(
              '${item.year}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
