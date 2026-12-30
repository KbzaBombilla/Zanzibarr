import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'catalog/catalog_screen.dart';
import 'accounts/account_service.dart';
import 'accounts/account_gate.dart';
import 'accounts/profile_picker_screen.dart';
import 'accounts/profile_sync.dart';
import 'l10n/app_localizations.dart';
import 'library/local_library_screen.dart';
import 'library/addon_library_preview.dart';
import 'library/local_library.dart';
import 'library/cloud_library.dart';
import 'metadata/metadata_service.dart';
import 'catalog/catalog_widgets.dart';
import 'player/player_format.dart';
import 'player/playback_history.dart';
import 'player/library_episode_run.dart';
import 'player/display_title.dart';
import 'player/playback_tabs.dart';
import 'player/player_launcher.dart';
import 'update/update_service.dart';
import 'search/search_screen.dart';
import 'settings/http_user_agent.dart';
import 'settings/indexer_settings.dart';
import 'settings/settings_screen.dart';
import 'settings/ui_preferences.dart';
import 'engine/native_engine_loader.dart';
import 'theme/marea_glass.dart';
import 'theme/marea_theme.dart';
import 'theme/holiday_effects.dart';
import 'theme/marea_tv.dart';
import 'tv_focus.dart';

const _nativeTvOs = String.fromEnvironment('ZANZIBARR_TV_OS');
const _startupBuildLabel = String.fromEnvironment('ZANZIBARR_BUILD_LABEL');

/// Gives the startup view one frame to paint, but never lets a missing native
/// frame prevent engine initialization and the error surface from running.
Future<void> waitForStartupFrame({Future<void>? frame}) =>
    (frame ?? WidgetsBinding.instance.endOfFrame).timeout(
      const Duration(milliseconds: 750),
      onTimeout: () {},
    );

Future<void> initializeNativeEngine(
  UiPreferencesController uiPreferences, {
  Future<void> Function()? engineInitializer,
}) async {
  // Tercih deposu hatası (ör. Android Keystore anahtarı yeniden kurulumda
  // geçersizleşti) motorun açılmasını engellemez; varsayılanlarla devam edilir.
  final watch = Stopwatch()..start();
  final preferencesLoaded = uiPreferences.load().catchError((Object error) {
    debugPrint('uiPreferences yüklenemedi, varsayılanlarla devam: $error');
  });
  // Motor yüklemesi sessizce hata verirse kullanıcı yalnızca "başlatılamadı"
  // ekranını görür; tanı için süre ve hata ayrıntısı günlüğe yazılır.
  final engine = (engineInitializer ?? initializeNativeRustEngine)();
  unawaited(
    engine.then(
      (_) {
        final ms = watch.elapsedMilliseconds;
        debugPrint('motor hazır: $ms ms');
      },
      onError: (Object error, StackTrace stack) {
        final ms = watch.elapsedMilliseconds;
        debugPrint('motor başlatılamadı ($ms ms): $error');
        debugPrintStack(stackTrace: stack);
      },
    ),
  );
  unawaited(
    preferencesLoaded.then((_) {
      final ms = watch.elapsedMilliseconds;
      debugPrint('tercihler hazır: $ms ms');
    }),
  );
  // Theme/locale are non-critical and may be backed by a slow or unavailable
  // platform key manager. They update the home screen when ready, but must not
  // hold the entire application behind the native engine startup gate.
  await engine;
  unawaited(HttpUserAgentStore().load().catchError((Object _) => ''));
}

/// İlk native çağrı hata verse veya takılsa bile boş pencere yerine anlaşılır
/// bir durum ve güvenli yeniden-deneme yolu gösterir.
class ZanzibarrBootstrap extends StatefulWidget {
  const ZanzibarrBootstrap({
    super.key,
    this.initialize,
    this.uiPreferences,
    this.debugNzbPath,
    this.navigatorKey,
    this.requireAccount = false,
  });

  final Future<void> Function()? initialize;
  final bool requireAccount;
  final UiPreferencesController? uiPreferences;

  /// Lets services outside the widget tree (the TV remote receiver) show
  /// dialogs and open the player.
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Teşhis kancası: verilirse uygulama doğrudan bu NZB ile açılır.
  final String? debugNzbPath;

  @override
  State<ZanzibarrBootstrap> createState() => _ZanzibarrBootstrapState();
}

class _ZanzibarrBootstrapState extends State<ZanzibarrBootstrap> {
  late Future<void> _initialization = _initializeAfterFirstFrame();

  Future<void> _initializeAfterFirstFrame() async {
    // Paint the startup/error surface before any synchronous dlopen/FRB work.
    // A timeout cannot interrupt a blocked native call, so the first frame and
    // Tizen's separate UI thread policy are deliberate parts of launch safety.
    await waitForStartupFrame();
    await _startInitialization();
  }

  Future<void>? _operation;

  Future<void> _startInitialization() {
    // A timeout only stops the UI from waiting; it cannot cancel native FRB
    // initialization. Retry attaches to that same operation rather than
    // invoking RustLib.init twice while the first reply is still pending.
    final operation = _operation ??= Future<void>.sync(
      widget.initialize ??
          () => initializeNativeEngine(
            widget.uiPreferences ??
                UiPreferencesController(UiPreferencesStore()),
          ),
    );
    return operation.timeout(const Duration(seconds: 25));
  }

  void _retry() {
    setState(() {
      _initialization = _startInitialization();
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _initialization,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done &&
          !snapshot.hasError) {
        return ZanzibarrApp(
          uiPreferences: widget.uiPreferences,
          navigatorKey: widget.navigatorKey,
          requireAccount: widget.requireAccount,
          home: widget.debugNzbPath != null
              ? PlayerLauncher.create(nzbPath: widget.debugNzbPath!)
              : null,
        );
      }
      final failed =
          snapshot.connectionState == ConnectionState.done && snapshot.hasError;
      return ZanzibarrApp(
        uiPreferences: widget.uiPreferences,
        home: _EngineStartupView(
          failed: failed,
          error: failed ? snapshot.error : null,
          onRetry: failed ? _retry : null,
        ),
      );
    },
  );
}

class ZanzibarrApp extends StatelessWidget {
  const ZanzibarrApp({super.key, this.home, this.uiPreferences, this.navigatorKey, this.requireAccount = false});

  final bool requireAccount;

  final GlobalKey<NavigatorState>? navigatorKey;

  final Widget? home;
  final UiPreferencesController? uiPreferences;

  @override
  Widget build(BuildContext context) {
    final controller = uiPreferences;
    return ListenableBuilder(
      listenable: controller ?? UiPreferencesController(UiPreferencesStore()),
      builder: (context, _) => MaterialApp(
        navigatorKey: navigatorKey,
        title: kAppName,
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: [
          for (final (locale, _) in supportedAppLocales) locale,
        ],
        locale: controller?.locale,
        themeMode: controller?.themeMode ?? ThemeMode.dark,
        theme: MareaTheme.light(),
        darkTheme: MareaTheme.dark(),
        // TV: scale Flutter UI, but keep the native webOS video viewport at 1x.
        builder: MareaTv.enabled
            ? (context, child) => TvRemoteNavigation(
                navigatorKey: navigatorKey,
                child: MareaTvScale(nativeVideoAware: true, child: child!),
              )
            : null,
        home: home ?? (requireAccount
            ? AccountGate(tv: MareaTv.enabled,
                showProfilePicker: !PlaybackTabsCoordinator.isEnabled,
                child: HomeScreen(uiPreferences: controller))
            : HomeScreen(uiPreferences: controller)),
      ),
    );
  }
}

class _EngineStartupView extends StatelessWidget {
  const _EngineStartupView({
    required this.failed,
    required this.onRetry,
    this.error,
  });

  final bool failed;
  final VoidCallback? onRetry;

  /// Başlatma hatasının teknik ayrıntısı; tanı için ekranda gösterilir.
  final Object? error;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: MareaTheme.backdrop(Brightness.dark),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (failed)
                  const Icon(
                    Icons.memory_rounded,
                    size: 34,
                    color: Colors.white54,
                  )
                else ...[
                  const MareaMark(size: 64),
                  const SizedBox(height: 18),
                  const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: MareaColors.lagoon,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  failed ? l10n.engineStartFailed : l10n.engineStarting,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (_startupBuildLabel.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _startupBuildLabel,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white24,
                      fontSize: 10,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
                if (failed) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.engineStartFailedHint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Text(
                        '$error',
                        textAlign: TextAlign.center,
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: MareaColors.coral,
                          fontSize: 11,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l10n.retry),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.uiPreferences,
    this.historyStore,
    this.updateService,
    this.tvLayout,
  });

  final UiPreferencesController? uiPreferences;

  /// 10-foot home for LG webOS / Samsung Tizen. Null = the build decides
  /// (`ZANZIBARR_TV_OS`); tests and previews force it.
  final bool? tvLayout;

  /// Testlerde sahte depo enjekte etmek için; null ise gerçek depo kullanılır.
  final PlaybackHistoryStore? historyStore;

  /// Testlerde sahte güncelleme servisi enjekte etmek için.
  final UpdateService? updateService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _pickingFile = false;
  bool _openingIndexer = false;
  final _tvCatalogFocus = FocusNode(debugLabel: 'TV home catalog');
  late final PlaybackHistoryStore _historyStore =
      widget.historyStore ?? PlaybackHistoryStore();
  late final UpdateService _updateService =
      widget.updateService ?? UpdateService();
  List<PlaybackHistoryEntry> _history = const [];
  int _historyReadGeneration = 0;
  bool get _isTvHistory => widget.tvLayout ?? isNativeTvBuild();

  @override
  void initState() {
    super.initState();
    if (widget.tvLayout ?? isNativeTvBuild()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent != false) {
          _tvCatalogFocus.requestFocus();
        }
      });
    }
    _loadHistory();
    AccountService.changes.addListener(_onAccountChanged);
    ProfileSync.shared.changes.addListener(_onProfileChanged);
    if (_isTvHistory) PlaybackHistoryStore.changes.addListener(_onProfileChanged);
    _profileTimer = Timer.periodic(const Duration(seconds: 45), (_) => unawaited(ProfileSync.shared.syncAll()));
    // Native TV packages are installed through their platform-specific test /
    // store flow. Avoid a startup PackageInfo + HTTP + secure-storage chain for
    // desktop/mobile update assets that these TV builds cannot install.
    if (_nativeTvOs.isEmpty) unawaited(_checkForUpdate());
  }

  Timer? _profileTimer;
  void _onProfileChanged() => unawaited(_loadHistory());
  void _onAccountChanged() {
    if (!mounted) return;
    if (_isTvHistory) setState(() => _history = const []);
    unawaited(_loadHistory());
  }
  @override
  void dispose() {
    _profileTimer?.cancel();
    _tvCatalogFocus.dispose();
    AccountService.changes.removeListener(_onAccountChanged);
    ProfileSync.shared.changes.removeListener(_onProfileChanged);
    PlaybackHistoryStore.changes.removeListener(_onProfileChanged);
    super.dispose();
  }

  Future<void> _checkForUpdate() async {
    try {
      final latest = await _updateService.checkForUpdate();
      if (!mounted || latest == null) return;
      await _showUpdateDialog(latest);
    } catch (_) {
      // Güncelleme kontrolü (ağ hatası vb.) uygulama açılışını engellemez.
    }
  }

  Future<void> _showUpdateDialog(ReleaseInfo release) async {
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) =>
          _UpdateDialog(release: release, service: _updateService, l10n: l10n),
    );
  }

  Future<void> _loadHistory() async {
    final generation = ++_historyReadGeneration;
    List<PlaybackHistoryEntry> entries;
    try {
      entries = await _historyStore.load();
    } catch (_) {
      // Geçmiş okunamazsa bölüm gizli kalır.
      return;
    }
    if (mounted && (!_isTvHistory || generation == _historyReadGeneration)) {
      setState(() => _history = entries);
    }
  }

  Future<void> _removeHistoryEntry(PlaybackHistoryEntry entry) async {
    try {
      await _historyStore.remove(entry.nzbPath, entryKey: entry.entryKey);
      // The resume frame is private data tied to this entry; drop it too.
      unawaited(PlaybackThumbnailStore.delete(entry.nzbPath, entry.entryKey));
    } catch (_) {
      // Silme başarısızsa liste eski hâliyle kalır.
      return;
    }
    await _loadHistory();
  }

  Future<void> _openPath(String path, {String? entryKey}) async {
    try {
      // Series details already own their cross-NZB run. For Continue
      // Watching, create the same short-lived handoff from the cached catalog.
      if (LibraryEpisodeRun.active != null || PlaybackTabsCoordinator.isEnabled) {
        final local = await CloudLibrary.shared.preparePlayback(path);
        if (!mounted) return;
        await PlaybackTabsCoordinator.open(context, local, entryKey: entryKey);
      } else {
        var current = path;
        var selectedEntry = entryKey;
        List<LocalLibraryItem> library = const [];
        try {
          library = await LocalLibraryStore.shared.loadSnapshot()
              .timeout(const Duration(seconds: 2));
        } catch (_) {}
        while (mounted) {
          final local = await CloudLibrary.shared.preparePlayback(current);
          if (!mounted) return;
          final next = nextFromLibrarySnapshot(library, current);
          final language = Localizations.localeOf(context).languageCode;
          final label = next == null ? null : nowWatchingTitle(
            formatPlaybackTitle(title: next.title, season: next.season,
                episode: next.episode, languageCode: language),
            languageCode: language,
          );
          final run = next == null ? null : LibraryEpisodeRun(local, label);
          if (run != null) LibraryEpisodeRun.active = run;
          try {
            await PlaybackTabsCoordinator.open(context, local, entryKey: selectedEntry);
          } finally {
            if (identical(LibraryEpisodeRun.active, run)) LibraryEpisodeRun.active = null;
          }
          if (run?.advance != true || next == null || !mounted) break;
          current = next.nzbPath;
          selectedEntry = null;
        }
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context).errorOpenNzb('$error')),
      ));
      return;
    }
    // Oynatıcıdan dönüşte izleme ilerlemesi tazelenir.
    await _loadHistory();
  }

  Future<void> _pickAndPlay(BuildContext context) async {
    if (_pickingFile) return;
    setState(() => _pickingFile = true);
    try {
      final file = await openFile(acceptedTypeGroups: _nzbTypeGroups());
      if (file == null || !context.mounted) return;
      // En iOS el selector puede devolver archivos cuya extensión iOS no
      // reconoce como NZB (ver _nzbTypeGroups), así que validamos el contenido
      // antes de arrancar el motor en lugar de dejar que falle más adelante.
      if (!await _looksLikeNzb(file)) {
        throw const FormatException('selected file is not a valid .nzb');
      }
      if (!context.mounted) return;
      await _openPath(file.path);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).errorOpenNzb('$error')),
        ),
      );
    } finally {
      if (mounted) setState(() => _pickingFile = false);
    }
  }

  /// Filtros del selector de archivos por plataforma.
  ///
  /// En iOS, `file_selector_ios` usa `UIDocumentPickerViewController`, que
  /// exige identificadores de tipo uniforme (UTI) y **ignora** `extensions`.
  /// Como `.nzb` no es un UTI del sistema, declaramos uno propio
  /// (`org.zanzibarr.nzb`, ver ios/Runner/Info.plist) y añadimos `public.xml`
  /// y `public.data` como respaldo, de modo que el explorador siempre se abra
  /// y permita elegir el archivo aunque iOS no reconozca la extensión. Lo
  /// elegido se valida después con [_looksLikeNzb]. El resto de plataformas
  /// conservan el filtro por extensión original.
  List<XTypeGroup> _nzbTypeGroups() {
    final isIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    if (isIOS) {
      return const [
        XTypeGroup(
          label: 'NZB',
          uniformTypeIdentifiers: [
            'org.zanzibarr.nzb',
            'public.xml',
            'public.data',
          ],
        ),
      ];
    }
    return const [XTypeGroup(label: 'NZB', extensions: ['nzb'])];
  }

  /// Comprobación ligera de que el archivo elegido es un NZB: primero por
  /// extensión y, si no, inspeccionando la cabecera en busca de la etiqueta
  /// raíz `<nzb` o de la DTD de newzbin. No sustituye al análisis del motor.
  Future<bool> _looksLikeNzb(XFile file) async {
    if (file.name.toLowerCase().endsWith('.nzb')) return true;
    try {
      // Only the first 64 KB are inspected: never load a multi-MB NZB fully.
      final head = <int>[];
      await for (final chunk in file.openRead(0, 65536)) {
        head.addAll(chunk);
      }
      final text = String.fromCharCodes(head).toLowerCase();
      return text.contains('<nzb') || text.contains('newzbin.com/dtd/2003/nzb');
    } catch (_) {
      return false;
    }
  }

  /// Indexer ayarları tamamsa arama ekranını açar; eksikse önce bilgilendirip
  /// ayarlar ekranına götürür.
  Future<void> _openIndexerSearch(BuildContext context) async {
    if (_openingIndexer) return;
    setState(() => _openingIndexer = true);
    try {
      IndexerSettings settings;
      try {
        settings = await IndexerSettingsStore().load();
      } catch (_) {
        // Secure storage okunamazsa ayarları yeniden girmeye yönlendir.
        settings = const IndexerSettings();
      }
      if (!context.mounted) return;
      if (settings.isComplete) {
        await Navigator.of(
          context,
        ).push(_fadeRoute(SearchScreen(uiPreferences: widget.uiPreferences)));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).indexerMissingHint),
          ),
        );
        await Navigator.of(
          context,
        ).push(_fadeRoute(SettingsScreen(uiPreferences: widget.uiPreferences)));
      }
    } finally {
      if (mounted) setState(() => _openingIndexer = false);
    }
  }

  /// TMDB kataloğunu açar; indexer ayarı gerekmez (katalog yalnız TMDB
  /// anahtarı ister, o da kendi ekranında yönlendirilir).
  void _openCatalog(BuildContext context) {
    Navigator.of(
      context,
    ).push(_fadeRoute(CatalogScreen(uiPreferences: widget.uiPreferences)));
  }

  void _openLibrary(BuildContext context) {
    Navigator.of(
      context,
    ).push(_fadeRoute(LocalLibraryScreen(onPlay: (path) => _openPath(path))));
  }

  Future<void> _openMobileSettings() async {
    final es = Localizations.localeOf(context).languageCode == 'es';
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.folder_open_rounded),
            title: Text(es ? 'Gestión de biblioteca' : 'Library management'),
            onTap: () => Navigator.pop(sheetContext, 'library'),
          ),
          if (addonsPreviewEnabled)
            ListTile(
              leading: const Icon(Icons.extension_outlined),
              title: Text(es ? 'Fuentes de contenido' : 'Content sources'),
              subtitle: Text(es ? 'Configurar addon' : 'Configure addon'),
              onTap: () => Navigator.pop(sheetContext, 'addons'),
            ),
          ListTile(
            leading: const Icon(Icons.settings_rounded),
            title: Text(es ? 'Proveedor y reproductor' : 'Provider and player'),
            onTap: () => Navigator.pop(sheetContext, 'settings'),
          ),
        ]),
      ),
    );
    if (!mounted) return;
    if (choice == 'library') {
      await Navigator.of(context).push(_fadeRoute(LocalLibraryScreen(
        onPlay: (path) => _openPath(path), managementOnly: true,
      )));
    } else if (choice == 'addons' && addonsPreviewEnabled) {
      await Navigator.of(context).push(_fadeRoute(const AddonLibraryPreviewScreen()));
    } else if (choice == 'settings') {
      await Navigator.of(context).push(_fadeRoute(
        SettingsScreen(uiPreferences: widget.uiPreferences),
      ));
    }
  }

  Future<void> _openTvSettings() async {
    final es = Localizations.localeOf(context).languageCode == 'es';
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(es ? 'Ajustes de Marea' : 'Marea settings'),
        children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'library'),
            child: Text(es ? 'Cuenta y biblioteca Cloud' : 'Account and cloud library')),
          if (addonsPreviewEnabled && PlayerLauncher.supportsDirectVideo)
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'addons'),
              child: Text(es ? 'Fuentes de contenido' : 'Content sources')),
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'settings'),
            child: Text(es ? 'Proveedor y reproductor' : 'Provider and player')),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'library') {
      await Navigator.of(context).push(_fadeRoute(LocalLibraryScreen(
        onPlay: (path) => _openPath(path), managementOnly: true,
      )));
    } else if (choice == 'addons' && addonsPreviewEnabled &&
        PlayerLauncher.supportsDirectVideo) {
      await Navigator.of(context).push(_fadeRoute(const AddonLibraryPreviewScreen()));
    } else if (choice == 'settings') {
      await Navigator.of(context).push(_fadeRoute(SettingsScreen(uiPreferences: widget.uiPreferences)));
    }
  }

  void _openSettings(BuildContext context) {
    Navigator.of(
      context,
    ).push(_fadeRoute(SettingsScreen(uiPreferences: widget.uiPreferences)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS &&
        PlayerLauncher.supportsFileSelection && _nativeTvOs.isEmpty) {
      final es = Localizations.localeOf(context).languageCode == 'es';
      return LocalLibraryScreen(
        catalogHome: true,
        cinematicHome: true,
        onProfiles: ProfilePickerAccess.maybeOf(context),
        onPlay: (path) => _openPath(path),
        onSettings: _openMobileSettings,
        homeContinue: _history.isEmpty
            ? null
            : _HomeContinue(
                title: es ? 'Seguir viendo' : 'Continue watching',
                entries: _history,
                onOpen: (entry) =>
                    _openPath(entry.nzbPath, entryKey: entry.entryKey),
                onRemove: _removeHistoryEntry,
              ),
        historyContent: _history.isEmpty
            ? Center(child: Text(es ? 'No tienes contenido empezado.' : 'Nothing in progress.'))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _ContinueWatchingSection(
                    entries: _history,
                    onOpen: (entry) => _openPath(entry.nzbPath, entryKey: entry.entryKey),
                    onRemove: _removeHistoryEntry,
                  ),
                ],
              ),
      );
    }
    if ((widget.tvLayout ?? isNativeTvBuild()) && _nativeTvOs.isNotEmpty) {
      final es = Localizations.localeOf(context).languageCode == 'es';
      return LocalLibraryScreen(
        catalogHome: true,
        cinematicHome: true,
        televisionHome: true,
        onProfiles: ProfilePickerAccess.maybeOf(context),
        onPlay: (path) => _openPath(path),
        onSettings: _openTvSettings,
        homeContinue: _history.isEmpty ? null : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(32, 16, 32, 8),
              child: Text(es ? 'Seguir viendo' : 'Continue watching',
                style: Theme.of(context).textTheme.titleLarge)),
            TvHistoryRail(
              count: _history.length,
              itemBuilder: (_, index) {
                final entry = _history[index];
                return _HistoryCard(
                  key: ValueKey('tv:${entry.nzbPath}:${entry.entryKey}'),
                  entry: entry,
                  inlineRemove: false,
                  onOpen: () => _openPath(entry.nzbPath, entryKey: entry.entryKey),
                  onRemove: () => _removeHistoryEntry(entry),
                );
              },
            ),
          ],
        ),
        historyContent: _history.isEmpty
            ? Center(child: Text(es ? 'No tienes contenido empezado.' : 'Nothing in progress.'))
            : TvHistoryGrid(
                count: _history.length,
                itemBuilder: (context, index) {
                  final entry = _history[index];
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _HistoryCard(
                        key: ValueKey('tv-history:${entry.nzbPath}:${entry.entryKey}'),
                        entry: entry,
                        inlineRemove: false,
                        onOpen: () => _openPath(entry.nzbPath, entryKey: entry.entryKey),
                        onRemove: () => _removeHistoryEntry(entry),
                      ),
                      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
                        onPressed: () => _removeHistoryEntry(entry),
                        icon: const Icon(Icons.close, size: 16),
                        label: Text(l10n.historyRemoveTooltip),
                      )),
                    ],
                  );
                },
              ),
      );
    }
    if (widget.tvLayout ?? isNativeTvBuild()) {
      return HolidayOverlay(child: _TvHome(
        catalogFocus: _tvCatalogFocus,
        history: _history,
        busyIndexer: _openingIndexer,
        busyFile: _pickingFile,
        cloudCatalog: _nativeTvOs.isNotEmpty,
        onCatalog: () => _nativeTvOs.isNotEmpty ? _openLibrary(context) : _openCatalog(context),
        onIndexer: () => _openIndexerSearch(context),
        onPickFile: PlayerLauncher.supportsFileSelection
            ? () => _pickAndPlay(context)
            : null,
        onLibrary: PlayerLauncher.supportsFileSelection
            ? () => _openLibrary(context)
            : null,
        onSettings: () => _openSettings(context),
        onProfiles: ProfilePickerAccess.maybeOf(context),
        onOpen: (entry) => _openPath(entry.nzbPath, entryKey: entry.entryKey),
        onRemove: _removeHistoryEntry,
      ));
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? Colors.white : Colors.black;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: MareaTheme.backdrop(Theme.of(context).brightness),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: _GlassIconButton(
                    icon: Icons.settings_rounded,
                    tooltip: AppLocalizations.of(
                      context,
                    ).providerSettingsTooltip,
                    onPressed: () => _openSettings(context),
                  ),
                ),
              ),
            ),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 72, 28, 36),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _AppLogoMark(),
                      const SizedBox(height: 18),
                      Text(
                        kAppName.toLowerCase(),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              color: foreground.withValues(
                                alpha: isDark ? 0.95 : 0.85,
                              ),
                            ),
                      ),
                      const SizedBox(height: 8),
                      const MareaWaveDivider(height: 14),
                      const SizedBox(height: 34),
                      if (PlayerLauncher.supportsFileSelection) ...[
                        _OpenMediaCard(
                          busy: _pickingFile,
                          icon: Icons.folder_open_rounded,
                          title: l10n.selectNzbAndPlay,
                          subtitle: l10n.selectNzbHint,
                          // TV kumandasında D-pad gezintisinin başlayabilmesi
                          // için ilk odak bu kartta kalır.
                          autofocus: true,
                          onPressed: () => _pickAndPlay(context),
                        ),
                        const SizedBox(height: 12),
                      ],
                      _OpenMediaCard(
                        busy: _openingIndexer,
                        icon: Icons.travel_explore_rounded,
                        title: l10n.searchIndexerCard,
                        subtitle: l10n.searchIndexerCardHint,
                        autofocus: !PlayerLauncher.supportsFileSelection,
                        onPressed: () => _openIndexerSearch(context),
                      ),
                      const SizedBox(height: 12),
                      _OpenMediaCard(
                        busy: false,
                        icon: Icons.local_movies_rounded,
                        title: l10n.catalogCardTitle,
                        subtitle: l10n.catalogCardHint,
                        onPressed: () => _openCatalog(context),
                      ),
                      // NZB kitaplığı NZB'leri dosya seçiciyle alır; seçici
                      // olmayan TV yapılarında gösterilmez.
                      if (PlayerLauncher.supportsFileSelection) ...[
                        const SizedBox(height: 12),
                        _OpenMediaCard(
                          busy: false,
                          icon: Icons.video_library_rounded,
                          title: l10n.libraryCardTitle,
                          subtitle: l10n.libraryCardHint,
                          onPressed: () => _openLibrary(context),
                        ),
                      ],
                      if (_history.isNotEmpty) ...[
                        const SizedBox(height: 28),
                        _ContinueWatchingSection(
                          entries: _history,
                          onOpen: (entry) => _openPath(
                            entry.nzbPath,
                            entryKey: entry.entryKey,
                          ),
                          onRemove: _removeHistoryEntry,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Route<T> _fadeRoute<T>(Widget page, {bool opaque = true}) =>
    PageRouteBuilder<T>(
      opaque: opaque,
      // Marea "tide" motion: fade in while rising a few pixels, 240 ms with
      // a soft settle.
      transitionDuration: MareaMotion.duration,
      reverseTransitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (_, animation, _) => page,
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.03), end: Offset.zero)
              .animate(CurvedAnimation(
                parent: animation,
                curve: MareaMotion.curve,
                reverseCurve: Curves.easeInCubic,
              )),
          child: child,
        ),
      ),
    );

/// Bajamar home for the TV (seen from the sofa, ~3 m): designed on a
/// 1920×1080 canvas and scaled to the screen, big focus targets with a
/// coral halo, the tide tint of what you were watching behind it.
class _TvHome extends StatelessWidget {
  const _TvHome({
    required this.catalogFocus,
    required this.history,
    required this.busyIndexer,
    required this.busyFile,
    required this.onCatalog,
    this.cloudCatalog = false,
    required this.onIndexer,
    required this.onPickFile,
    required this.onLibrary,
    required this.onSettings,
    this.onProfiles,
    required this.onOpen,
    required this.onRemove,
  });

  final List<PlaybackHistoryEntry> history;
  final FocusNode catalogFocus;
  final bool busyIndexer;
  final bool busyFile;
  final VoidCallback onCatalog;
  final bool cloudCatalog;
  final VoidCallback onIndexer;
  final VoidCallback? onPickFile;
  final VoidCallback? onLibrary;
  final VoidCallback onSettings;
  final VoidCallback? onProfiles;
  final ValueChanged<PlaybackHistoryEntry> onOpen;
  final ValueChanged<PlaybackHistoryEntry> onRemove;

  static String _greeting(bool es) {
    final hour = DateTime.now().hour;
    if (hour >= 6 && hour < 13) return es ? 'Buenos días.' : 'Good morning.';
    if (hour >= 13 && hour < 21) {
      return es ? 'Buenas tardes.' : 'Good afternoon.';
    }
    return es ? 'Buenas noches.' : 'Good evening.';
  }

  /// «Corrientes S01E03 1080p.mkv» → «Corrientes»: the tint follows the
  /// title, like its generated poster.
  static String _displayTitle(PlaybackHistoryEntry entry) {
    final info = parseLibraryRelease(entry.title);
    final title = info.season != null
        ? info.seriesTitle
        : MetadataService.parseRelease(entry.title).title;
    return (title ?? entry.title).trim();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final es = Localizations.localeOf(context).languageCode == 'es';
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    // Everything below is measured on 1920×1080; 720p panels scale down.
    final scale = (size.width / 1920).clamp(0.5, 2.0);
    final tint = history.isEmpty
        ? MareaColors.deepGlow
        : mareaAmbientTint(context, _displayTitle(history.first));
    final tiles = <Widget>[
      _TvActionTile(
        primary: true,
        autofocus: true,
        focusNode: catalogFocus,
        icon: cloudCatalog ? Icons.cloud_outlined : Icons.local_movies_rounded,
        title: cloudCatalog ? (es ? 'Biblioteca Cloud' : 'Cloud library') : l10n.catalogCardTitle,
        subtitle: cloudCatalog
            ? (es ? 'Tus películas y series sincronizadas' : 'Your synced movies and series')
            : (es ? 'Películas y series para esta noche' : 'Movies and series for tonight'),
        onPressed: onCatalog,
      ),
      _TvActionTile(
        busy: busyIndexer,
        icon: Icons.travel_explore_rounded,
        title: l10n.searchIndexerCard,
        subtitle: l10n.searchIndexerCardHint,
        onPressed: onIndexer,
      ),
      if (onPickFile != null)
        _TvActionTile(
          busy: busyFile,
          icon: Icons.folder_open_rounded,
          title: l10n.selectNzbAndPlay,
          subtitle: l10n.selectNzbHint,
          onPressed: onPickFile!,
        ),
      if (onLibrary != null)
        _TvActionTile(
          icon: Icons.video_library_rounded,
          title: l10n.libraryCardTitle,
          subtitle: l10n.libraryCardHint,
          onPressed: onLibrary!,
        ),
    ];
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: MareaAmbient(
        tint: tint,
        center: const Alignment(-0.55, -0.9),
        radius: 1.25,
        child: FittedBox(
          fit: BoxFit.contain,
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: 1920,
            height: size.height / scale,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(96, 44, 96, 64),
              clipBehavior: Clip.none,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const MareaLockup(size: 44),
                      const Spacer(),
                      if (onProfiles != null) MareaFocusHalo(radius: 40, child: IconButton(
                        tooltip: es ? 'Cambiar de perfil' : 'Switch profile',
                        iconSize: 40, onPressed: onProfiles,
                        icon: const Icon(Icons.account_circle_outlined),
                      )),
                      MareaFocusHalo(
                        radius: 40,
                        child: Tooltip(
                          message: l10n.providerSettingsTooltip,
                          child: IconButton(
                            onPressed: onSettings,
                            iconSize: 40,
                            padding: const EdgeInsets.all(18),
                            color: MareaColors.foam,
                            style: IconButton.styleFrom(
                              backgroundColor: MareaGlass.fill(context),
                              shape: const CircleBorder(
                                side: BorderSide(color: Color(0x24FFFFFF)),
                              ),
                            ),
                            icon: const Icon(Icons.settings_rounded),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 40),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${_greeting(es)}\n',
                          style: TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.w700,
                            color: MareaColors.foam.withValues(alpha: 0.62),
                          ),
                        ),
                        TextSpan(
                          text: es
                              ? 'Tu corriente de hoy'
                              : 'Your stream today',
                          style: const TextStyle(
                            fontSize: 72,
                            height: 1.1,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.5,
                            color: MareaColors.foam,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 40),
                  Row(
                    children: [
                      for (var i = 0; i < tiles.length; i++) ...[
                        if (i > 0) const SizedBox(width: 32),
                        SizedBox(
                          width: tiles.length > 3 ? 400 : 560,
                          height: 220,
                          child: tiles[i],
                        ),
                      ],
                    ],
                  ),
                  if (history.isNotEmpty) ...[
                    const SizedBox(height: 48),
                    Text(
                      es ? 'Sigue la corriente' : 'Keep watching',
                      style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                        color: MareaColors.foam,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 444,
                      // History cards are phone-sized: enlarge their text.
                      child: MediaQuery(
                        data: MediaQuery.of(
                          context,
                        ).copyWith(textScaler: const TextScaler.linear(1.5)),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.none,
                          itemCount: history.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 32),
                          itemBuilder: (_, index) => SizedBox(
                            width: 400,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                MareaFocusHalo(
                                  radius: 18,
                                  child: _HistoryCard(
                                    key: ValueKey(
                                      'tv:${history[index].nzbPath}:${history[index].entryKey}',
                                    ),
                                    entry: history[index],
                                    inlineRemove: false,
                                    onOpen: () => onOpen(history[index]),
                                    onRemove: () => onRemove(history[index]),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                MareaFocusHalo(
                                  radius: 24,
                                  child: TextButton.icon(
                                    onPressed: () => onRemove(history[index]),
                                    style: TextButton.styleFrom(
                                      foregroundColor: MareaColors.foam
                                          .withValues(alpha: 0.75),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 10,
                                      ),
                                    ),
                                    icon: const Icon(Icons.close_rounded, size: 20),
                                    label: Text(
                                      l10n.historyRemoveTooltip,
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TvActionTile extends StatelessWidget {
  const _TvActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onPressed,
    this.primary = false,
    this.autofocus = false,
    this.focusNode,
    this.busy = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onPressed;
  final bool primary;
  final bool autofocus;
  final FocusNode? focusNode;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final ink = primary ? MareaColors.onCoral : MareaColors.foam;
    return MareaFocusHalo(
      radius: 28,
      child: Material(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: primary
              ? BorderSide.none
              : const BorderSide(color: Color(0x24FFFFFF)),
        ),
        color: primary ? null : MareaGlass.fill(context),
        child: Ink(
          decoration: primary
              ? const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFFA77A), MareaColors.coral],
                  ),
                )
              : null,
          child: InkWell(
            autofocus: autofocus,
            focusNode: focusNode,
            onTap: busy ? null : onPressed,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox.square(
                    dimension: 56,
                    child: busy
                        ? Padding(
                            padding: const EdgeInsets.all(10),
                            child: CircularProgressIndicator(
                              strokeWidth: 4,
                              color: ink,
                            ),
                          )
                        : Icon(icon, size: 56, color: ink),
                  ),
                  const Spacer(),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 22,
                      color: ink.withValues(alpha: 0.72),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AppLogoMark extends StatelessWidget {
  const _AppLogoMark();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 92,
      height: 92,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: MareaColors.abyss,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: MareaColors.line),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 32,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: const MareaMark(size: 64),
    ),
  );
}

class _OpenMediaCard extends StatefulWidget {
  const _OpenMediaCard({
    required this.onPressed,
    required this.busy,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.autofocus = false,
  });

  final VoidCallback onPressed;
  final bool busy;
  final IconData icon;
  final String title;
  final String subtitle;

  /// TV kumandasında D-pad gezintisinin başlayabilmesi için ilk odağın bir
  /// kartta olması gerekir; yalnızca ilk kartta true olmalı.
  final bool autofocus;

  @override
  State<_OpenMediaCard> createState() => _OpenMediaCardState();
}

class _OpenMediaCardState extends State<_OpenMediaCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? Colors.white : Colors.black;
    final accent = Theme.of(context).colorScheme.primary;
    return Material(
      color: foreground.withValues(
        alpha: _focused ? (isDark ? 0.1 : 0.08) : (isDark ? 0.055 : 0.045),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: _focused ? accent : foreground.withValues(alpha: 0.1),
          width: _focused ? 1.8 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.busy ? null : widget.onPressed,
        hoverColor: foreground.withValues(alpha: 0.045),
        autofocus: widget.autofocus,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: foreground.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: widget.busy
                    ? Padding(
                        padding: const EdgeInsets.all(13),
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: foreground.withValues(alpha: 0.7),
                        ),
                      )
                    : Icon(
                        widget.icon,
                        size: 21,
                        color: foreground.withValues(alpha: 0.7),
                      ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.subtitle,
                      style: TextStyle(
                        color: foreground.withValues(alpha: 0.38),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (!widget.busy)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: foreground.withValues(alpha: 0.3),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final foreground = Theme.of(context).brightness == Brightness.dark
        ? Colors.white
        : Colors.black;
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 19),
        color: foreground.withValues(alpha: 0.6),
        style: IconButton.styleFrom(
          backgroundColor: foreground.withValues(alpha: 0.055),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
            side: BorderSide(color: foreground.withValues(alpha: 0.08)),
          ),
        ),
      ),
    );
  }
}

/// Ana ekrandaki "izlemeye devam et" bölümü: son oynatılan içeriklerin
/// ilerleme çubuklu listesi; dokunulunca kaldığı yerden açılır.
class _ContinueWatchingSection extends StatelessWidget {
  const _ContinueWatchingSection({
    required this.entries,
    required this.onOpen,
    required this.onRemove,
  });

  final List<PlaybackHistoryEntry> entries;
  final ValueChanged<PlaybackHistoryEntry> onOpen;
  final ValueChanged<PlaybackHistoryEntry> onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? Colors.white : Colors.black;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            l10n.continueWatching,
            style: TextStyle(
              color: foreground.withValues(alpha: 0.55),
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
        ),
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _HistoryCard(
              entry: entry,
              onOpen: () => onOpen(entry),
              onRemove: () => onRemove(entry),
            ),
          ),
      ],
    );
  }
}

/// Compact landscape cards on the native-TV home, independent of mobile.
class TvHistoryRail extends StatelessWidget {
  const TvHistoryRail({super.key, required this.count, required this.itemBuilder});

  final int count;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 236,
    child: ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      scrollDirection: Axis.horizontal,
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 14),
      itemBuilder: (context, index) => SizedBox(
        width: 208,
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(width: 208, child: itemBuilder(context, index)),
        ),
      ),
    ),
  );
}

/// The full TV history never stretches one entry to the whole viewport.
class TvHistoryGrid extends StatelessWidget {
  const TvHistoryGrid({super.key, required this.count, required this.itemBuilder});

  final int count;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: const EdgeInsets.all(24),
    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 208,
      mainAxisExtent: 276,
      crossAxisSpacing: 14,
      mainAxisSpacing: 12,
    ),
    itemCount: count,
    itemBuilder: (context, index) => Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 208, child: itemBuilder(context, index)),
    ),
  );
}

/// Marea home block: the latest entry as a hero card, the rest as a rail.
class _HomeContinue extends StatelessWidget {
  const _HomeContinue({
    required this.title,
    required this.entries,
    required this.onOpen,
    required this.onRemove,
  });

  final String title;
  final List<PlaybackHistoryEntry> entries;
  final ValueChanged<PlaybackHistoryEntry> onOpen;
  final ValueChanged<PlaybackHistoryEntry> onRemove;

  @override
  Widget build(BuildContext context) {
    final rest = entries.skip(1).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _HistoryCard(
            key: ValueKey('hero:${entries.first.nzbPath}:${entries.first.entryKey}'),
            entry: entries.first,
            onOpen: () => onOpen(entries.first),
            onRemove: () => onRemove(entries.first),
          ),
        ),
        if (rest.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          SizedBox(
            height: 236,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: rest.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, index) => SizedBox(
                width: 260,
                child: _HistoryCard(
                  key: ValueKey('${rest[index].nzbPath}:${rest[index].entryKey}'),
                  entry: rest[index],
                  onOpen: () => onOpen(rest[index]),
                  onRemove: () => onRemove(rest[index]),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _HistoryCard extends StatefulWidget {
  const _HistoryCard({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.onRemove,
    this.inlineRemove = true,
  });

  final PlaybackHistoryEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  /// The corner «×». The TV puts «Quitar» under the card instead, so the
  /// remote never lands on delete when moving down onto the card.
  final bool inlineRemove;

  @override
  State<_HistoryCard> createState() => _HistoryCardState();
}

class _HistoryCardState extends State<_HistoryCard> {
  bool _focused = false;
  // Shared instances: one card per history entry must not each load the
  // whole metadata/library caches nor race on writing the same cache file.
  MetadataService get _metadata => MetadataService.shared;
  Future<MediaMetadata?>? _media;
  Future<Uint8List?>? _thumbnail;
  LocalLibraryItem? _libraryItem;
  String? _locale;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lang = Localizations.localeOf(context).toLanguageTag();
    if (_locale != lang) { _locale = lang; _media = _resolve(lang); }
    _thumbnail ??= PlaybackThumbnailStore.load(widget.entry.nzbPath, widget.entry.entryKey);
  }
  @override
  void didUpdateWidget(covariant _HistoryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry != widget.entry) {
      _thumbnail = PlaybackThumbnailStore.load(widget.entry.nzbPath, widget.entry.entryKey);
    }
    if (oldWidget.entry.title != widget.entry.title || oldWidget.entry.nzbPath != widget.entry.nzbPath || oldWidget.entry.entryKey != widget.entry.entryKey) {
      _libraryItem = null;
      _media = _resolve(_locale ?? 'es-ES');
    }
  }
  Future<MediaMetadata?> _resolve(String language) async {
    try {
      final entry = widget.entry;
      final item = await LocalLibraryStore.shared.itemAtPath(entry.nzbPath);
      if (!mounted || widget.entry.nzbPath != entry.nzbPath || widget.entry.entryKey != entry.entryKey) return null;
      _libraryItem = item;
      final release = item?.releaseName ?? entry.title;
      final info = parseLibraryRelease(release);
      final id = item?.tmdbId ?? info.tmdbId;
      if (id != null) {
        return await _metadata.lookupById(tmdbId: id,
        mediaType: info.season != null ? 'tv' : 'movie', language: language);
      }
      final title = info.season != null ? info.seriesTitle : MetadataService.parseRelease(release).title;
      if (title == null || title.isEmpty || RegExp(r'^[a-fA-F0-9]{24,}$').hasMatch(title)) return null;
      return await _metadata.lookup(releaseTitle: title,
        mediaType: info.season != null ? 'tv' : 'movie', language: language);
    } catch (_) { return null; }
  }
  @override



  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final es = Localizations.localeOf(context).languageCode == 'es';
    final remaining = Duration(milliseconds: ((entry.durationSeconds - entry.positionSeconds) * 1000).round());
    return FutureBuilder<MediaMetadata?>(future: _media, builder: (context, metadata) {
      final item = _libraryItem;
      final release = item?.releaseName ?? entry.title;
      final info = parseLibraryRelease(release);
      final fallback = (item?.title ?? (info.season != null ? info.seriesTitle : MetadataService.parseRelease(release).title) ?? '').trim();
      final invalid = fallback.isEmpty || !fallback.contains(RegExp(r'\s')) && fallback.length > 22 ||
          fallback.contains('://') || fallback.contains('/') || RegExp(r'^[a-fA-F0-9]{16,}$').hasMatch(fallback);
      final title = metadata.data?.title ?? (invalid ? (es ? 'Contenido en progreso' : 'In progress') : fallback);
      final episode = info.season != null ? ' · T${info.season} E${info.episode}' : '';
      final posterPath = metadata.data?.posterUrl(width: 342);
      final backdrop = metadata.data?.backdropUrl(width: 780);
      return Material(
        color: theme.colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: _focused ? theme.colorScheme.primary : theme.dividerColor, width: MareaTv.enabled && _focused ? 2 : 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: widget.onOpen,
          focusColor: MareaTv.enabled ? Colors.transparent : null,
          hoverColor: MareaTv.enabled ? Colors.transparent : null,
          onFocusChange: (value) => setState(() => _focused = value),
          child: Column(mainAxisSize: MareaTv.enabled ? MainAxisSize.min : MainAxisSize.max, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AspectRatio(aspectRatio: 16 / 9, child: Stack(fit: StackFit.expand, children: [
              FutureBuilder<Uint8List?>(future: _thumbnail, builder: (context, frame) {
                // Without art: the generated Marea poster, full width.
                Widget poster() => posterPath == null && !invalid
                    ? MareaGeneratedPoster(title: title, icon: Icons.movie_outlined)
                    : ColoredBox(color: theme.colorScheme.surfaceContainerHighest,
                        child: Center(child: AspectRatio(aspectRatio: 2 / 3,
                          child: CatalogPoster(path: posterPath, icon: Icons.movie_outlined))));
                // Image hierarchy: captured frame → official backdrop →
                // official poster → designed placeholder (CatalogPoster).
                Widget cover() => backdrop != null
                    ? Image.network(backdrop, fit: BoxFit.cover, gaplessPlayback: true,
                        errorBuilder: (_, _, _) => poster())
                    : poster();
                if (frame.data == null) return cover();
                return Image.memory(frame.data!, fit: BoxFit.cover, gaplessPlayback: true,
                  errorBuilder: (_, _, _) => cover());
              }),
              const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter,
                end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xB8000000)]))),
              const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 52)),
              if (widget.inlineRemove) Positioned(top: 6, right: 6, child: IconButton(tooltip: l10n.historyRemoveTooltip,
                style: IconButton.styleFrom(backgroundColor: Colors.black54, foregroundColor: Colors.white),
                onPressed: widget.onRemove, icon: const Icon(Icons.close_rounded))),
              Positioned(left: 12, right: 12, bottom: 10, child: ClipRRect(borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: entry.progress, minHeight: 5, backgroundColor: Colors.white30))),
            ])),
            Padding(padding: const EdgeInsets.fromLTRB(14,12,14,14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$title$episode', maxLines: 2, overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 5),
              Text(entry.durationSeconds > 0 && remaining > Duration.zero
                ? l10n.historyRemaining(formatPlayerDuration(remaining)) : formatPlayerDuration(entry.position),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary)),
            ])),
          ]),
        ),
      );
    });
  }
}

/// Yeni sürüm bildirimi diyaloğu: notlar + atla/sonra/güncelle seçenekleri.
/// Android'de güncelleme APK'sı indirilip sistem yükleyicisine verilir;
/// diğer platformlarda release sayfası tarayıcıda açılır.
class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({
    required this.release,
    required this.service,
    required this.l10n,
  });

  final ReleaseInfo release;
  final UpdateService service;
  final AppLocalizations l10n;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  double _progress = 0;

  Future<void> _install() async {
    final l10n = widget.l10n;
    setState(() => _downloading = true);
    try {
      await widget.service.install(
        widget.release,
        onProgress: (value) => setState(() => _progress = value),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _downloading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.updateFailed('$error'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final release = widget.release;
    return AlertDialog(
      title: Text(l10n.updateAvailable),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Text(
            release.notes.trim(),
            style: const TextStyle(fontSize: 12.5, height: 1.45),
          ),
        ),
      ),
      actions: [
        if (_downloading)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: LinearProgressIndicator(
              value: _progress > 0 ? _progress : null,
              semanticsLabel: l10n.updateDownloading,
            ),
          )
        else ...[
          TextButton(
            onPressed: () {
              widget.service.skipVersion(release.version);
              Navigator.of(context).pop();
            },
            child: Text(l10n.updateSkip),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.updateLater),
          ),
          FilledButton(
            onPressed: _install,
            child: Text(
              widget.service.canAutoInstall
                  ? l10n.updateNow
                  : l10n.updateOpenPage,
            ),
          ),
        ],
      ],
    );
  }
}
