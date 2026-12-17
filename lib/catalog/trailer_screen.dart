import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../player/player_launcher.dart';
import 'catalog_service.dart';

/// Fragmanı **uygulama içi oynatıcıda** açar.
///
/// YouTube/Vimeo sayfaları doğrudan oynatılamaz; masaüstünde `yt-dlp` varsa
/// fragman tek bir mp4 dosyasına indirilip önbelleğe alınır ve media_kit ile
/// oynatılır. `yt-dlp` yoksa, indirme başarısızsa ya da platform mobilse
/// (binary yok) tarayıcıda açma seçeneği sunulur — ekran hiçbir durumda boş
/// kalmaz.
///
/// Neden indirme: YouTube artık ilerlemeli (progressive) akış sunmuyor, her
/// kalite ayrı video+ses parçası. `-g` iki ayrı URL döndürür ve media_kit tek
/// URL ile oynatamaz; yt-dlp'nin ffmpeg birleştirmesi tek dosya üretir.
/// Önbellek dosya adı: yt-dlp anahtarları `A-Za-z0-9_-` dışında karakter
/// içerebilir, dosya sisteminde güvenli ada çevrilir.
String trailerCacheName(String key) =>
    key.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_');

/// Fragmanın **en az 720p** inmesini isteyen yt-dlp biçim zinciri.
///
/// H.264 (avc1) her zaman önce gelir: her yerde çözülür ve donanım
/// hızlandırma kullanır; AV1 eski makinelerde kare düşürür. Üst sınır 1080p —
/// 4K fragman indirmeyi ve çözmeyi gereksiz ağırlaştırır. Hiç 720p yoksa
/// (eski/kısa klipler) alt kalitelere düşülür, aksi halde video açılmazdı.
const trailerFormat =
    'bv*[height>=720][height<=1080][vcodec^=avc1][ext=mp4]+ba[ext=m4a]/'
    'bv*[height>=720][height<=1080][vcodec^=avc1]+ba[ext=m4a]/'
    'bv*[height>=720][height<=1080][ext=mp4]+ba[ext=m4a]/'
    'bv*[height<=720][vcodec^=avc1][ext=mp4]+ba[ext=m4a]/'
    'bv*[height<=720]+ba/b';

/// Önbellekteki fragman 720p'nin altındaysa yeniden indirilir.
/// [height] bilinmiyorsa (ffprobe yok) önbellek olduğu gibi kullanılır.
bool trailerNeedsUpgrade(int? height) => height != null && height < 720;

/// Use the provider's official page, not an extracted video stream.
/// iOS uses SFSafariViewController; an external browser is the fallback.
Future<bool> openMobileTrailer(
  CatalogVideo video, {
  Future<bool> Function(Uri, LaunchMode)? launcher,
}) async {
  final uri = Uri.tryParse(video.pageUrl);
  if (uri == null || uri.scheme != 'https' ||
      (uri.host != 'www.youtube.com' && uri.host != 'vimeo.com')) {
    return false;
  }
  final open = launcher ?? ((Uri url, LaunchMode mode) =>
      launchUrl(url, mode: mode));
  for (final mode in [LaunchMode.inAppBrowserView, LaunchMode.externalApplication]) {
    try {
      if (await open(uri, mode)) return true;
    } catch (_) {
      // Try the next supported mode.
    }
  }
  return false;
}

class TrailerScreen extends StatefulWidget {
  const TrailerScreen({super.key, required this.video, this.title});

  final CatalogVideo video;

  /// Pencere başlığı için yedek metin (video adı boşsa kullanılır).
  final String? title;

  @override
  State<TrailerScreen> createState() => _TrailerScreenState();
}

class _TrailerScreenState extends State<TrailerScreen> {
  Widget? _localPlayer;
  bool _ready = false;
  bool _failed = false;
  bool _openingMobile = false;
  bool get _mobile => Platform.isIOS || Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    if (_mobile) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openMobile());
      });
    } else {
      _start();
    }
  }

  Future<void> _openMobile() async {
    if (_openingMobile || !mounted) return;
    setState(() { _openingMobile = true; _failed = false; });
    final opened = await openMobileTrailer(widget.video);
    if (!mounted) return;
    setState(() { _openingMobile = false; _failed = !opened; });
  }

  Future<void> _start() async {
    final url = await _prepare(widget.video);
    if (!mounted) return;
    if (url == null) {
      setState(() => _failed = true);
      return;
    }
    try {
      final localPlayer = PlayerLauncher.createLocalVideo(
        url,
        onError: _localPlaybackFailed,
      );
      // Native TV profiles have no media_kit builder: keep the browser action.
      if (localPlayer == null) {
        setState(() => _failed = true);
        return;
      }
      setState(() {
        _localPlayer = localPlayer;
        _ready = true;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _localPlaybackFailed() {
    if (!mounted) return;
    setState(() {
      _localPlayer = null;
      _ready = false;
      _failed = true;
    });
  }

  /// Süren indirmeler: aynı fragman iki ekranda açılırsa tek indirme paylaşılır,
  /// iki yt-dlp aynı önbellek dosyasına yazmaz.
  static final Map<String, Future<Uri?>> _downloads = {};

  /// Fragmanı indirip önbellekteki dosyanın yolunu döndürür.
  ///
  /// Aynı video ikinci kez açıldığında indirme atlanır. Hedef en az 720p
  /// (en fazla 1080p); eski sürümlerin 720p altı önbelleği bir kez yenilenir.
  Future<Uri?> _prepare(CatalogVideo video) {
    final name = trailerCacheName(video.key);
    return _downloads[name] ??= _download(
      video,
      name,
    ).whenComplete(() => _downloads.remove(name));
  }

  Future<Uri?> _download(CatalogVideo video, String name) async {
    if (Platform.isAndroid || Platform.isIOS) return null;
    try {
      final rootPath = (await getApplicationSupportDirectory()).path;
      final dirPath = '$rootPath/trailers';
      final dir = Directory(dirPath);
      final cached = await _cached(dir, name);
      if (cached != null) {
        if (!trailerNeedsUpgrade(await _videoHeight(cached))) {
          return cached.uri;
        }
        // Düşük çözünürlüklü eski önbellek: yt-dlp var olan dosyanın üzerine
        // yazmadığı için önce silinir, sonra yeniden indirilir.
        await cached.delete();
      }
      await dir.create(recursive: true);
      final exitCode = await _runYtDlp(video.pageUrl, '$dirPath/$name.%(ext)s');
      final file = await _cached(dir, name);
      if (exitCode == 0 && file != null) return file.uri;
      // Yarım kalan indirme önbellekte kalırsa fragman bir daha açılmazdı.
      if (file != null) await file.delete();
    } catch (_) {
      // yt-dlp yok, ağ hatası ya da süre aşımı: tarayıcı seçeneğine düşülür.
    }
    return null;
  }

  /// Biçim zinciri son çare olarak birleştirme yapmayan tek parçaya düşebilir;
  /// çıktı mp4 değil webm/mkv olur. Yalnızca bitmiş dosyalar sayılır.
  static const _cacheExtensions = ['mp4', 'mkv', 'webm'];

  Future<File?> _cached(Directory dir, String name) async {
    for (final ext in _cacheExtensions) {
      final file = File('${dir.path}/$name.$ext');
      if (await file.exists() && await file.length() > 0) return file;
    }
    return null;
  }

  /// Finder'dan açılan macOS uygulaması kabuk PATH'ini almaz; Homebrew
  /// dizinleri PATH'te olmadığı için yt-dlp kurulu olsa da bulunamazdı.
  static const _ytDlpCandidates = <String>[
    'yt-dlp',
    '/opt/homebrew/bin/yt-dlp',
    '/usr/local/bin/yt-dlp',
  ];

  /// yt-dlp'yi çalıştırır. Süre aşımında süreç öldürülür: aksi halde indirme
  /// arka planda sürüp önbelleğe yarım dosya bırakırdı.
  static Future<int> _runYtDlp(String pageUrl, String output) async {
    for (final executable in _ytDlpCandidates) {
      final Process process;
      try {
        process = await Process.start(executable, <String>[
          '-f',
          trailerFormat,
          '--merge-output-format',
          'mp4',
          '-o',
          output,
          '--no-playlist',
          '--no-warnings',
          '--no-progress',
          pageUrl,
        ]);
      } on ProcessException {
        continue; // Bu yol yok: sıradaki aday denenir.
      }
      // Boru dolup süreci kilitlemesin.
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      try {
        return await process.exitCode.timeout(const Duration(minutes: 3));
      } on TimeoutException {
        process.kill();
        return -1;
      }
    }
    // Hiçbir aday çalıştırılamadı: çağıran taraf tarayıcı seçeneğine düşer.
    return -1;
  }

  /// Önbellekteki dosyanın yüksekliği; ffprobe yoksa null döner ve önbellek
  /// olduğu gibi kullanılır (gereksiz yeniden indirme yapılmaz).
  Future<int?> _videoHeight(File file) async {
    try {
      final result = await Process.run('ffprobe', <String>[
        '-v',
        'error',
        '-select_streams',
        'v:0',
        '-show_entries',
        'stream=height',
        '-of',
        'csv=p=0',
        file.path,
      ]).timeout(const Duration(seconds: 10));
      if (result.exitCode != 0) return null;
      return int.tryParse((result.stdout as String).trim());
    } catch (_) {
      return null;
    }
  }

  Future<void> _openExternal() async {
    try {
      final opened = await launchUrl(
        Uri.parse(widget.video.pageUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) setState(() => _failed = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = widget.video.name.isNotEmpty
        ? widget.video.name
        : (widget.title ?? l10n.catalogTrailerLabel);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: l10n.catalogOpenInBrowser,
            icon: const Icon(Icons.open_in_browser_rounded),
            onPressed: _openExternal,
          ),
        ],
      ),
      body: Center(child: _body(l10n)),
    );
  }

  Widget _body(AppLocalizations l10n) {
    if (_mobile) {
      final es = Localizations.localeOf(context).languageCode == 'es';
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.play_circle_outline, size: 64, color: Colors.white70),
            const SizedBox(height: 16),
            Text(
              _failed
                ? (es ? 'No se pudo abrir el tráiler. Puedes volver a intentarlo.' : 'Could not open the trailer. Try again.')
                : (es ? 'Reproducción desde la página oficial del vídeo.' : 'Playback from the official video page.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _openingMobile ? null : _openMobile,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(es ? 'Ver tráiler' : 'Watch trailer'),
            ),
            if (_openingMobile) const Padding(
              padding: EdgeInsets.all(12), child: CircularProgressIndicator(),
            ),
            TextButton(
              onPressed: _openingMobile ? null : _openExternal,
              child: Text(l10n.catalogOpenInBrowser),
            ),
          ],
        ),
      );
    }
    if (_failed) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.movie_filter_rounded,
              size: 56,
              color: Colors.white70,
            ),
            const SizedBox(height: 12),
            Text(
              l10n.catalogTrailerUnavailable,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 15),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _openExternal,
              icon: const Icon(Icons.open_in_browser_rounded),
              label: Text(l10n.catalogOpenInBrowser),
            ),
          ],
        ),
      );
    }
    final localPlayer = _localPlayer;
    if (!_ready || localPlayer == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            l10n.catalogTrailerLoading,
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      );
    }
    return localPlayer;
  }
}
