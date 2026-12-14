import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'catalog/catalog_screen.dart';
import 'l10n/app_localizations.dart';
import 'library/local_library_screen.dart';
import 'library/local_library.dart';
import 'metadata/metadata_service.dart';
import 'catalog/catalog_widgets.dart';
import 'player/player_format.dart';
import 'player/playback_history.dart';
import 'player/playback_tabs.dart';
import 'player/player_launcher.dart';
import 'update/update_service.dart';
import 'search/search_screen.dart';
import 'settings/indexer_settings.dart';
import 'settings/settings_screen.dart';
import 'settings/ui_preferences.dart';
import 'engine/native_engine_loader.dart';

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
}

/// İlk native çağrı hata verse veya takılsa bile boş pencere yerine anlaşılır
/// bir durum ve güvenli yeniden-deneme yolu gösterir.
class ZanzibarrBootstrap extends StatefulWidget {
  const ZanzibarrBootstrap({
    super.key,
    this.initialize,
    this.uiPreferences,
    this.debugNzbPath,
  });

  final Future<void> Function()? initialize;
  final UiPreferencesController? uiPreferences;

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
  const ZanzibarrApp({super.key, this.home, this.uiPreferences});

  final Widget? home;
  final UiPreferencesController? uiPreferences;

  static const _accent = Color(0xFFFF453A);

  @override
  Widget build(BuildContext context) {
    final controller = uiPreferences;
    return ListenableBuilder(
      listenable: controller ?? UiPreferencesController(UiPreferencesStore()),
      builder: (context, _) => MaterialApp(
        title: 'Zanzibarr',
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
        theme: _buildLightTheme(),
        darkTheme: _buildDarkTheme(),
        home: home ?? HomeScreen(uiPreferences: controller),
      ),
    );
  }

  ThemeData _buildDarkTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _accent,
      brightness: Brightness.dark,
      surface: const Color(0xFF141416),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF09090B),
      canvasColor: const Color(0xFF17171A),
      dividerColor: Colors.white.withValues(alpha: 0.08),
      appBarTheme: const AppBarTheme(
        elevation: 0,
        centerTitle: false,
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: _inputTheme(
        fill: Colors.white.withValues(alpha: 0.055),
        border: Colors.white.withValues(alpha: 0.1),
      ),
      filledButtonTheme: _filledButtonTheme(
        background: Colors.white,
        foreground: Colors.black,
      ),
      snackBarTheme: _snackBarTheme(const Color(0xF228282C)),
      tooltipTheme: _tooltipTheme(const Color(0xF22A2A2D), Colors.white),
      focusColor: _accent.withValues(alpha: 0.24),
      outlinedButtonTheme: _outlinedButtonTheme(),
      textButtonTheme: _textButtonTheme(),
      iconButtonTheme: _iconButtonTheme(),
      segmentedButtonTheme: _segmentedButtonTheme(),
    );
  }

  ThemeData _buildLightTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _accent,
      brightness: Brightness.light,
      surface: const Color(0xFFFFFFFF),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF5F5F7),
      canvasColor: Colors.white,
      dividerColor: Colors.black.withValues(alpha: 0.08),
      appBarTheme: const AppBarTheme(
        elevation: 0,
        centerTitle: false,
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: _inputTheme(
        fill: Colors.black.withValues(alpha: 0.045),
        border: Colors.black.withValues(alpha: 0.14),
      ),
      filledButtonTheme: _filledButtonTheme(
        background: Colors.black,
        foreground: Colors.white,
      ),
      snackBarTheme: _snackBarTheme(const Color(0xF2323236)),
      tooltipTheme: _tooltipTheme(const Color(0xF2323236), Colors.white),
      focusColor: _accent.withValues(alpha: 0.18),
      outlinedButtonTheme: _outlinedButtonTheme(),
      textButtonTheme: _textButtonTheme(),
      iconButtonTheme: _iconButtonTheme(),
      segmentedButtonTheme: _segmentedButtonTheme(),
    );
  }

  InputDecorationTheme _inputTheme({
    required Color fill,
    required Color border,
  }) => InputDecorationTheme(
    filled: true,
    fillColor: fill,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _accent, width: 1.2),
    ),
  );

  /// TV (D-pad) odak göstergesi: odaklanan kontrol accent çerçeve ve hafif
  /// dolguyla belirginleşir. `null` dönen durumlar alt katman stiline düşer;
  /// fare/dokunma davranışı değişmez.
  static ButtonStyle _tvFocusStyle(ButtonStyle base) => base.copyWith(
    overlayColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? _accent.withValues(alpha: 0.22)
          : null,
    ),
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? const BorderSide(color: _accent, width: 1.8)
          : null,
    ),
  );

  FilledButtonThemeData _filledButtonTheme({
    required Color background,
    required Color foreground,
  }) => FilledButtonThemeData(
    style: _tvFocusStyle(
      FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
    ),
  );

  OutlinedButtonThemeData _outlinedButtonTheme() =>
      OutlinedButtonThemeData(style: _tvFocusStyle(const ButtonStyle()));

  TextButtonThemeData _textButtonTheme() =>
      TextButtonThemeData(style: _tvFocusStyle(const ButtonStyle()));

  IconButtonThemeData _iconButtonTheme() =>
      IconButtonThemeData(style: _tvFocusStyle(const ButtonStyle()));

  SegmentedButtonThemeData _segmentedButtonTheme() =>
      SegmentedButtonThemeData(style: _tvFocusStyle(const ButtonStyle()));

  SnackBarThemeData _snackBarTheme(Color background) => SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: background,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  );

  TooltipThemeData _tooltipTheme(Color background, Color foreground) =>
      TooltipThemeData(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(7),
        ),
        textStyle: TextStyle(color: foreground, fontSize: 11),
        waitDuration: const Duration(milliseconds: 450),
      );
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
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.2),
            radius: 1.1,
            colors: [Color(0xFF17191D), Color(0xFF09090B)],
          ),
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
                else
                  const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white70,
                    ),
                  ),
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
                          color: Color(0xFFFF9F0A),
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
  });

  final UiPreferencesController? uiPreferences;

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
  late final PlaybackHistoryStore _historyStore =
      widget.historyStore ?? PlaybackHistoryStore();
  late final UpdateService _updateService =
      widget.updateService ?? UpdateService();
  List<PlaybackHistoryEntry> _history = const [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
    // Native TV packages are installed through their platform-specific test /
    // store flow. Avoid a startup PackageInfo + HTTP + secure-storage chain for
    // desktop/mobile update assets that these TV builds cannot install.
    if (_nativeTvOs.isEmpty) unawaited(_checkForUpdate());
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
    List<PlaybackHistoryEntry> entries;
    try {
      entries = await _historyStore.load();
    } catch (_) {
      // Geçmiş okunamazsa bölüm gizli kalır.
      return;
    }
    if (mounted) setState(() => _history = entries);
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
    await PlaybackTabsCoordinator.open(context, path, entryKey: entryKey);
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
      final bytes = await file.readAsBytes();
      final head = bytes.length > 65536 ? bytes.sublist(0, 65536) : bytes;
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
            title: Text(es ? 'Gestionar biblioteca NZB' : 'Manage NZB library'),
            onTap: () => Navigator.pop(sheetContext, 'library'),
          ),
          ListTile(
            leading: const Icon(Icons.play_circle_outline),
            title: Text(es ? 'Abrir un NZB' : 'Open an NZB'),
            onTap: () => Navigator.pop(sheetContext, 'play'),
          ),
          ListTile(
            leading: const Icon(Icons.settings_rounded),
            title: Text(es ? 'Proveedor y reproductor' : 'Provider and player'),
            onTap: () => Navigator.pop(sheetContext, 'settings'),
          ),
          ListTile(
            leading: const Icon(Icons.travel_explore_rounded),
            title: Text(AppLocalizations.of(context).searchIndexerCard),
            onTap: () => Navigator.pop(sheetContext, 'indexer'),
          ),
          ListTile(
            leading: const Icon(Icons.movie_filter_outlined),
            title: Text(AppLocalizations.of(context).catalogCardTitle),
            onTap: () => Navigator.pop(sheetContext, 'catalog'),
          ),
        ]),
      ),
    );
    if (!mounted) return;
    if (choice == 'library') {
      await Navigator.of(context).push(_fadeRoute(LocalLibraryScreen(
        onPlay: (path) => _openPath(path), managementOnly: true,
      )));
    } else if (choice == 'play') {
      await _pickAndPlay(context);
    } else if (choice == 'settings') {
      await Navigator.of(context).push(_fadeRoute(
        SettingsScreen(uiPreferences: widget.uiPreferences),
      ));
    } else if (choice == 'indexer') {
      await _openIndexerSearch(context);
    } else if (choice == 'catalog') {
      await Navigator.of(context).push(_fadeRoute(
        CatalogScreen(uiPreferences: widget.uiPreferences),
      ));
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
        onPlay: (path) => _openPath(path),
        onSettings: _openMobileSettings,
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? Colors.white : Colors.black;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          // Koyu modda logo zeminiyle aynı lacivert aile (logo: #0B0E17);
          // açık modda aynı ailenin aydınlık karşılığı.
          gradient: RadialGradient(
            center: const Alignment(0, -0.35),
            radius: 1.15,
            colors: isDark
                ? const [Color(0xFF161D33), Color(0xFF05070D)]
                : const [Color(0xFFFFFFFF), Color(0xFFDDE3F2)],
          ),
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
                      const SizedBox(height: 20),
                      Text(
                        'Zanzibarr',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: foreground.withValues(
                                alpha: isDark ? 0.9 : 0.75,
                              ),
                              fontWeight: FontWeight.w600,
                              letterSpacing: 5.2,
                            ),
                      ),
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
      transitionDuration: const Duration(milliseconds: 190),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (_, animation, _) => page,
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        child: child,
      ),
    );

class _AppLogoMark extends StatelessWidget {
  const _AppLogoMark();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      decoration: const BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 32,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Image.asset('assets/zanzibarr-logo.png', width: 92, height: 92),
      ),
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

class _HistoryCard extends StatefulWidget {
  const _HistoryCard({
    required this.entry,
    required this.onOpen,
    required this.onRemove,
  });

  final PlaybackHistoryEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: _focused ? theme.colorScheme.primary : theme.dividerColor)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: widget.onOpen, onFocusChange: (value) => setState(() => _focused = value),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AspectRatio(aspectRatio: 16 / 9, child: Stack(fit: StackFit.expand, children: [
              FutureBuilder<Uint8List?>(future: _thumbnail, builder: (context, frame) {
                Widget poster() => ColoredBox(color: theme.colorScheme.surfaceContainerHighest,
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
              Positioned(top: 6, right: 6, child: IconButton(tooltip: l10n.historyRemoveTooltip,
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
