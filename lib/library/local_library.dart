import '../accounts/profile_sync.dart';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../metadata/metadata_service.dart';
import 'cloud_library.dart';
import 'resolution_observations.dart';
import '../storage/off_thread.dart';
import '../storage/container_paths.dart';

/// Bir `.nzb` dosyasının "NZB kitaplığım" ekranındaki karşılığı.
@immutable
class LocalLibraryItem {
  const LocalLibraryItem({
    required this.nzbPath,
    required this.releaseName,
    required this.title,
    required this.year,
    required this.imported,
    this.folder,
    this.tmdbId,
    this.season,
    this.episode,
    this.episodeTitle,
  });

  /// Oynatıcıya verilen yol.
  final String nzbPath;

  /// TMDB aramasında kullanılan özgün sürüm/dosya adı.
  final String releaseName;

  final String title;
  final int? year;

  /// Dosya uygulamanın kendi kitaplık klasöründe mi (silinebilir).
  final bool imported;

  /// Masaüstünde "Klasör ekle" ile eklenen dış klasör; yoksa null.
  final String? folder;

  /// Addaki `[tmdbid=…]`: filmde filmin, bölümde dizinin TMDB kimliği.
  final int? tmdbId;

  final int? season;
  final int? episode;

  /// "01x04 - Bölüm adı [...]" biçimindeki bölüm adı.
  final String? episodeTitle;

  bool get isEpisode => season != null && episode != null;
}

/// Aynı diziye ait bölümler (TMDB kimliğine, yoksa dizi adına göre).
@immutable
class LocalSeries {
  const LocalSeries({
    required this.key,
    required this.title,
    required this.tmdbId,
    required this.episodes,
    this.aliases = const [],
  });

  final String key;

  /// Addan çıkarılan dizi adı; Reborn bölüm adlarında yoktur (boş kalır),
  /// o zaman ad TMDB'den gelir.
  final String title;
  final int? tmdbId;

  /// Sezon ve bölüm numarasına göre sıralı.
  final List<LocalLibraryItem> episodes;

  /// Original grouping keys, retained for existing favorites.
  final List<String> aliases;

  int get episodeCount => episodes.map((e) => (e.season, e.episode)).toSet().length;

  List<int> get seasons =>
      episodes.map((e) => e.season!).toSet().toList()..sort();
}

/// Bölümleri dizilere toplar; dizi sırası addır (adsızlar sonda).
List<LocalSeries> groupSeries(Iterable<LocalLibraryItem> items) {
  final groups = <String, List<LocalLibraryItem>>{};
  for (final item in items.where((i) => i.isEpisode)) {
    final key = item.tmdbId != null
        ? 'tmdb:${item.tmdbId}'
        : 'title:${item.title.toLowerCase()}';
    groups.putIfAbsent(key, () => []).add(item);
  }
  final series = [
    for (final entry in groups.entries)
      LocalSeries(
        key: entry.key,
        title: entry.value.first.title,
        tmdbId: entry.value.first.tmdbId,
        episodes: entry.value
          ..sort((a, b) {
            final bySeason = a.season!.compareTo(b.season!);
            return bySeason != 0 ? bySeason : a.episode!.compareTo(b.episode!);
          }),
      ),
  ];
  series.sort((a, b) {
    if (a.title.isEmpty != b.title.isEmpty) return a.title.isEmpty ? 1 : -1;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });
  return series;
}

/// Merge groups only when their TV metadata identifies the same TMDB series.
/// Keep distinct NZB paths as playable alternatives and never change storage.
List<LocalSeries> mergeResolvedSeries(
  Iterable<LocalSeries> raw,
  Map<String, int> resolvedIds,
) {
  final groups = <String, List<LocalSeries>>{};
  for (final series in raw) {
    final id = series.tmdbId ?? resolvedIds[series.key];
    groups.putIfAbsent(id == null ? series.key : 'tmdb:$id', () => []).add(series);
  }
  final result = <LocalSeries>[];
  for (final group in groups.values) {
    if (group.length == 1) {
      result.add(group.single);
      continue;
    }
    // Prefer a stable explicit-ID group, otherwise a deterministic raw key.
    group.sort((a, b) {
      if ((a.tmdbId != null) != (b.tmdbId != null)) {
        return a.tmdbId != null ? -1 : 1;
      }
      return a.key.compareTo(b.key);
    });
    final first = group.first;
    final seen = <String>{};
    final episodes = [
      for (final series in group)
        for (final episode in series.episodes)
          if (seen.add(episode.nzbPath)) episode,
    ]..sort((a, b) {
        final bySeason = a.season!.compareTo(b.season!);
        if (bySeason != 0) return bySeason;
        final byEpisode = a.episode!.compareTo(b.episode!);
        return byEpisode != 0 ? byEpisode : a.nzbPath.compareTo(b.nzbPath);
      });
    result.add(LocalSeries(
      key: first.key,
      title: first.title,
      tmdbId: first.tmdbId ?? resolvedIds[first.key],
      episodes: episodes,
      aliases: [
        for (final series in group) ...[series.key, ...series.aliases],
      ],
    ));
  }
  return result;
}

/// Next chronological episode only; don't silently jump over a missing
/// chapter within the same season. Alternative copies stay grouped.
List<LocalLibraryItem> nextLibraryEpisode(
  Iterable<LocalLibraryItem> items, LocalLibraryItem current, {
  int? expectedSeasonEpisodes,
}) {
  final next = items.where((e) =>
      e.season == current.season && e.episode == current.episode! + 1).toList();
  if (next.isNotEmpty) return next;
  if (expectedSeasonEpisodes != null && current.episode! < expectedSeasonEpisodes) return const [];
  if (items.any((e) => e.season == current.season && e.episode! > current.episode!)) {
    return const [];
  }
  return items.where((e) => e.season == current.season! + 1 && e.episode == 1).toList();
}

final _tmdbIdPattern = RegExp(r'tmdb(?:id)?[=:-](\d+)', caseSensitive: false);

/// "S01E04" ya da "01x04"; önünde harf/rakam olmamalı ("1920x1080" değil).
final _episodePattern = RegExp(
  r'(?:^|[^0-9a-z])(?:s(\d{1,2})[ ._-]?e(\d{1,3})|(\d{1,2})x(\d{2,3}))'
  r'(?![0-9])',
  caseSensitive: false,
);

// Legacy Spanish release labels: Cap.101 = S01E01, Cap.0102 = S01E02.
// Require an explicit chapter label and exactly three or four digits.
final _chapterPattern = RegExp(
  r'(?:^|[\s._\-\[(])cap(?:[ií]tulo)?[. _-]*(\d{1,2})(\d{2})(?=$|[\s._\-\])])',
  caseSensitive: false,
);
final _seasonLabel = RegExp(
  r'[ ._-]+\d{1,2}[ ._-]+temporada\b',
  caseSensitive: false,
);
final _acronym = RegExp(r'\b(?:[A-Z][.-]){2,}[A-Z]\b\.?');

// Increment only when the parsed metadata changes, not for NZB content.
const _releaseParserVersion = 2;

String _episodeSeriesTitle(String before) {
  // Both "S.W.A.T. Exiles" and "S-W-A-T-Exiles" should resolve to
  // the same search title; preserve ordinary hyphenated titles.
  var title = before.replaceAllMapped(
    _acronym,
    (match) => match.group(0)!.replaceAll(RegExp(r'[.-]'), ''),
  );
  final seasonLabel = _seasonLabel.firstMatch(title);
  if (seasonLabel != null) {
    title = title.substring(0, seasonLabel.start).replaceAll('-', ' ');
  }
  title = MetadataService.parseRelease(title).title;
  return title.replaceAll(RegExp(r'[\s\-]+$'), '').trim();
}

/// Sürüm adındaki TMDB kimliği ve bölüm bilgisi (yan etkisiz).
({
  int? tmdbId,
  int? season,
  int? episode,
  String? seriesTitle,
  String? episodeTitle,
})
parseLibraryRelease(String release) {
  final tmdbId = int.tryParse(
    _tmdbIdPattern.firstMatch(release)?.group(1) ?? '',
  );
  final explicit = _episodePattern.firstMatch(release);
  final chapter = explicit == null ? _chapterPattern.firstMatch(release) : null;
  final match = explicit ?? chapter;
  if (match == null ||
      (chapter != null &&
          (int.parse(chapter.group(1)!) == 0 ||
              int.parse(chapter.group(2)!) == 0))) {
    return (
      tmdbId: tmdbId,
      season: null,
      episode: null,
      seriesTitle: null,
      episodeTitle: null,
    );
  }
  final season = int.parse(match.group(1) ?? match.group(3)!);
  final episode = int.parse(match.group(2) ?? match.group(4)!);
  final seriesTitle = _episodeSeriesTitle(release.substring(0, match.start));
  // Bölüm adı yalnızca "01x04 - Ad [..]" biçiminde güvenilir; sahne
  // adlarında (S01E04.1080p.WEB) eşleşmeden sonrası teknik etikettir.
  String? episodeTitle;
  final after = release.substring(match.end);
  final named = RegExp(r'^\s+-\s+([^\[\(]+)').firstMatch(after);
  if (named != null) {
    final text = named
        .group(1)!
        .replaceAll(
          RegExp(r'\.(mkv|mp4|avi|m4v|ts)$', caseSensitive: false),
          '',
        )
        .trim();
    if (text.isNotEmpty) episodeTitle = text;
  }
  return (
    tmdbId: tmdbId,
    season: season,
    episode: episode,
    seriesTitle: seriesTitle.isEmpty ? null : seriesTitle,
    episodeTitle: episodeTitle,
  );
}

const _videoExtensions = {
  'mkv',
  'mp4',
  'avi',
  'm4v',
  'mov',
  'ts',
  'm2ts',
  'wmv',
  'webm',
};

/// Bir NZB için gösterilecek başlığı çözer (yan etkisiz; test edilebilir).
///
/// Sıra: aynı adlı `.manifest.json` yan dosyası (Reborn biçimi:
/// `files[].original_name`, en büyük video dosyası) → NZB başlığındaki
/// `<meta type="title|name">` → dosya adı. Reborn NZB'lerinin adı karma
/// (hash) olduğundan asıl başlık yan dosyadan gelir.
({String releaseName, String title, int? year}) resolveNzbTitle({
  required String fileName,
  String? manifestJson,
  String? nzbHead,
}) {
  String? release;
  if (manifestJson != null) release = _releaseFromManifest(manifestJson);
  if ((release == null || release.isEmpty) && nzbHead != null) {
    release = _releaseFromNzbHead(nzbHead);
  }
  if (release == null || release.trim().isEmpty) release = fileName;
  release = release.trim();
  final parsed = MetadataService.parseRelease(release);
  final stem = fileName.replaceAll(RegExp(r'\.nzb$', caseSensitive: false), '');
  final title = parsed.title.isEmpty ? stem : parsed.title;
  return (releaseName: release, title: title, year: parsed.year);
}

String? _releaseFromManifest(String json) {
  try {
    final data = jsonDecode(json);
    if (data is! Map) return null;
    final files = data['files'];
    if (files is! List) return null;
    String? best;
    var bestSize = -1;
    var bestIsVideo = false;
    for (final file in files) {
      if (file is! Map) continue;
      final raw =
          (file['original_name'] ?? file['publish_name'] ?? file['path'])
              ?.toString();
      if (raw == null || raw.trim().isEmpty) continue;
      final name = raw.split(RegExp(r'[\\/]')).last.trim();
      if (name.isEmpty) continue;
      final size = file['size'] is num ? (file['size'] as num).toInt() : 0;
      final dot = name.lastIndexOf('.');
      final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
      final isVideo = _videoExtensions.contains(ext);
      final better =
          best == null ||
          (isVideo && !bestIsVideo) ||
          (isVideo == bestIsVideo && size > bestSize);
      if (better) {
        best = name;
        bestSize = size;
        bestIsVideo = isVideo;
      }
    }
    return best;
  } catch (_) {
    return null;
  }
}

final _metaTitle = RegExp(
  r'''<meta\s+type\s*=\s*["'](?:title|name)["']\s*>([^<]+)</meta>''',
  caseSensitive: false,
);

String? _releaseFromNzbHead(String head) {
  final match = _metaTitle.firstMatch(head);
  if (match == null) return null;
  return match
      .group(1)!
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&')
      .trim();
}

/// A preview is non-destructive; only an explicitly confirmed plan is applied.
class LibraryDuplicatePlan {
  LibraryDuplicatePlan._(this.analyzed, this.protectedHistory, this._choices);

  final int analyzed;
  final int protectedHistory;
  final List<_DuplicateChoice> _choices;
  int get exactCount => _choices.where((c) => c.exact).length;
  int get probableCount =>
      _choices.where((c) => !c.exact && !c.differentSize).length;
  int get differentSizeCount => _choices.where((c) => c.differentSize).length;
  int get externalCount => _choices.where((c) => !c.copy.item.imported).length;
}

class LibraryCleanupResult {
  const LibraryCleanupResult({
    required this.moved,
    required this.hidden,
    required this.skipped,
  });
  final int moved;
  final int hidden;
  final int skipped;
}

class _CleanupSnapshot {
  const _CleanupSnapshot(
    this.item,
    this.reference,
    this.signature,
    this.manifestKey,
    this.videoSize,
    this.technicalKey,
  );
  final LocalLibraryItem item;
  final String reference;
  final String signature;
  final String? manifestKey;
  final int? videoSize;
  final String? technicalKey;
}

class _DuplicateChoice {
  const _DuplicateChoice(
    this.copy,
    this.keeper, {
    required this.exact,
    this.differentSize = false,
  });
  final _CleanupSnapshot copy;
  final _CleanupSnapshot keeper;
  final bool exact;
  final bool differentSize;
}

/// NZB kitaplığı: uygulamanın kendi klasörüne içe aktarılan NZB'ler ve
/// (Windows/Linux'ta) kullanıcının eklediği dış klasörler.
///
/// Öğeler saklanmaz, her seferinde klasörler taranarak üretilir; yalnızca
/// dış klasörlerin listesi `folders.json`'da tutulur.
class LocalLibraryStore {
  LocalLibraryStore({this.directory});

  /// Process-wide store for the app (history cards, library screens). Its
  /// read cache is loaded once instead of once per widget.
  static final LocalLibraryStore shared = LocalLibraryStore();

  /// Bumped when titles arrive from outside the visible screen (a phone
  /// sending to the TV) so open library screens rescan.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  /// Testlerde geçici kök; null ise uygulama destek dizini.
  final Directory? directory;

  static const _dirName = 'nzb_library';
  static const _foldersFile = 'folders.json';
  static const _headBytes = 16 * 1024;
  final Map<String, dynamic> _readCache = {};
  Future<void>? _cacheReady;
  bool _cacheDirty = false;

  Future<File> _cacheFile() async => File(
    '${(await libraryDirectory()).path}${Platform.pathSeparator}read_cache_v4.json',
  );
  Future<void> _ensureReadCache() => _cacheReady ??= () async {
    try {
      final text = await (await _cacheFile()).readAsString();
      final value = text.length > 256 * 1024
          ? await jsonDecodeOffThread(text)
          : jsonDecode(text);
      if (value is Map<String, dynamic>) _readCache.addAll(value);
    } catch (_) {}
  }();
  Future<void> _flushReadCache() async {
    if (!_cacheDirty) return;
    try {
      final file = await _cacheFile();
      final temp = File(
        '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      final snapshot = Map<String, dynamic>.of(_readCache);
      final text = snapshot.length > 2000
          ? await jsonEncodeOffThread(snapshot)
          : jsonEncode(snapshot);
      await temp.writeAsString(text, flush: true);
      await temp.rename(file.path);
      _cacheDirty = false;
    } catch (_) {}
  }

  Future<String> _stamp(File file) async {
    final st = await file.stat();
    if (st.type != FileSystemEntityType.file) return '-';
    return '${st.size}:${st.modified.microsecondsSinceEpoch}:${st.changed.microsecondsSinceEpoch}';
  }

  /// [sidecarExists] comes from the directory listing during scans: when the
  /// listing proves there is no manifest, its stat (always '-') is skipped.
  Future<String> _pairStamp(File file, {bool? sidecarExists}) async {
    final own = await _stamp(file);
    final side = sidecarExists == false
        ? '-'
        : await _stamp(_sidecarFor(file.path));
    return '$own|$side';
  }

  Future<Map<String, dynamic>> _cacheRecord(
    File file, {
    bool? sidecarExists,
  }) async {
    await _ensureReadCache();
    final stamp = await _pairStamp(file, sidecarExists: sidecarExists);
    final old = _readCache[file.path];
    if (old is Map<String, dynamic> && old['stamp'] == stamp) return old;
    final record = <String, dynamic>{'stamp': stamp};
    _readCache[file.path] = record;
    _cacheDirty = true;
    return record;
  }

  Future<String> _cachedFingerprint(File file) async {
    final record = await _cacheRecord(file);
    if (record['fingerprint'] is String) return record['fingerprint'] as String;
    final value = await _nzbFingerprint(file);
    record['fingerprint'] = value;
    _cacheDirty = true;
    return value;
  }

  Future<String> _cachedSignature(File file) async {
    final record = await _cacheRecord(file);
    if (record['signature'] is String) return record['signature'] as String;
    final value = await _snapshotSignature(file);
    record['signature'] = value;
    _cacheDirty = true;
    return value;
  }

  // Read a known library item directly; history never needs a complete scan.
  Future<LocalLibraryItem?> itemAtPath(String path) async {
    try {
      if (directory == null && CloudLibrary.isCloudPath(path)) {
        final cloud = CloudLibrary.shared;
        final config = await cloud.config();
        final entry = await cloud.entryAtPath(path);
        if (config == null || entry == null) return null;
        return _cloudItem(entry, await cloud.pathFor(config, entry));
      }
      path = await ContainerPaths.current.resolveExisting(path);
      final file = File(path);
      if (!path.toLowerCase().endsWith('.nzb') || !await file.exists()) {
        return null;
      }
      final library = await libraryDirectory();
      return await _itemFor(
        file,
        // Only files directly inside the app's own library are deletable.
        imported: file.parent.path == library.path,
      );
    } catch (_) {
      return null;
    }
  }

  Future<Directory> libraryDirectory() async {
    final root = directory ?? await getApplicationSupportDirectory();
    final dir = Directory('${root.path}${Platform.pathSeparator}$_dirName');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _foldersFileHandle() async {
    final dir = await libraryDirectory();
    return File('${dir.path}${Platform.pathSeparator}$_foldersFile');
  }

  Future<List<String>> loadFolders() async {
    try {
      final file = await _foldersFileHandle();
      if (!await file.exists()) return const [];
      final data = jsonDecode(await file.readAsString());
      if (data is! List) return const [];
      return data.whereType<String>().where((p) => p.isNotEmpty).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveFolders(List<String> folders) async {
    final file = await _foldersFileHandle();
    final temp = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    await temp.writeAsString(jsonEncode(folders), flush: true);
    await temp.rename(file.path);
  }

  Future<void> addFolder(String path) async {
    final folders = await loadFolders();
    if (folders.contains(path)) return;
    await _saveFolders([...folders, path]);
  }

  Future<void> removeFolder(String path) async {
    final folders = await loadFolders();
    await _saveFolders(folders.where((p) => p != path).toList());
  }

  /// Kitaplık klasörünü ve eklenen dış klasörleri tarar; başlığa göre sıralı.
  // Marea's iPhone catalog has exactly one source: the private cloud.
  // Keep the other platform/test stores independent.
  bool get isNativeTv => directory == null &&
      const String.fromEnvironment('ZANZIBARR_TV_OS').isNotEmpty;

  bool get cloudOnly => !kIsWeb && directory == null &&
      (defaultTargetPlatform == TargetPlatform.iOS || isNativeTv);

  // The legacy inbox no longer participates in scanning or polling on iOS.
  bool get supportsSyncFolder => false;

  /// Remove only verified local mirrors from the two app-owned NZB roots.
  /// Never recursively delete an entire app container or an external folder.
  Future<({int removed, int retained, int failed})> clearCloudMirrors({
    required Set<String> protectedPaths,
  }) async {
    if (!cloudOnly || isNativeTv) throw StateError('Cloud-only cleanup is for iPhone');
    final cloud = CloudLibrary.shared;
    final count = await cloud.refresh();
    final catalog = await cloud.cachedCatalog();
    if (count == null || catalog == null || catalog.entries.length != count) {
      throw StateError('No verified cloud catalog available');
    }
    final inbox = Directory('${(await getApplicationDocumentsDirectory()).path}${Platform.pathSeparator}NZB');
    final imported = await libraryDirectory();
    final signatures = catalog.entries.map((e) => e.contentSignature).toSet();
    final protected = protectedPaths.map(ContainerPaths.current.stableKey).toSet();
    final result = await removeCatalogMatchedLocalCopies(
      imported: imported, inbox: inbox, signatures: signatures,
      protected: (path) => protected.contains(ContainerPaths.current.stableKey(path)),
    );
    // Detach legacy external folders, but do not modify their files.
    await _saveFolders(const []);
    _readCache.clear();
    _cacheDirty = true;
    await _flushReadCache();
    LocalLibraryStore.changes.value++;
    return result;
  }

  Future<Directory> syncFolder() async {
    final root = await getApplicationDocumentsDirectory();
    final dir = Directory('${root.path}${Platform.pathSeparator}NZB');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<bool> _completeNzb(File file) async {
    RandomAccessFile? handle;
    try {
      final stat = await file.stat();
      if (DateTime.now().difference(stat.modified).inSeconds < 3) return false;
      // A file whose size/dates did not change since it was last seen
      // complete is still complete: avoid re-reading thousands of tails on
      // every foreground poll of the synced folder.
      final record = await _cacheRecord(file);
      if (record['complete'] == true) return true;
      handle = await file.open();
      final size = await handle.length();
      if (size == 0) return false;
      await handle.setPosition(size > 4096 ? size - 4096 : 0);
      final tail = utf8.decode(await handle.read(4096), allowMalformed: true);
      final complete = RegExp(
        r'</(?:[a-zA-Z0-9_]+:)?nzb\s*>',
        caseSensitive: false,
      ).hasMatch(tail);
      if (complete) {
        record['complete'] = true;
        _cacheDirty = true;
      }
      return complete;
    } catch (_) {
      return false;
    } finally {
      await handle?.close();
    }
  }

  Future<String> syncSignature() async {
    if (!supportsSyncFolder) return '';
    final dir = await syncFolder();
    final signatures = <String>[];
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final path = entity.path.toLowerCase();
      if (!path.endsWith('.nzb') && !path.endsWith('.manifest.json')) continue;
      if (path.endsWith('.nzb') && !await _completeNzb(entity)) continue;
      final stat = await entity.stat();
      signatures.add(
        '${entity.path}|${stat.size}|${stat.modified.microsecondsSinceEpoch}',
      );
    }
    signatures.sort();
    return jsonEncode(signatures);
  }

  /// Remember when this installation first observed a catalog item.
  /// The first scan establishes a baseline, not a fictional release date.
  Future<Map<String, int>> recordCatalogArrivals(List<LocalLibraryItem> items) async {
    if (items.isEmpty) return {};
    final dir = await libraryDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}catalog_arrivals_v1.json');
    final exists = await file.exists();
    final seen = <String, int>{};
    if (exists) {
      final value = jsonDecode(await file.readAsString());
      if (value is! Map) throw const FormatException('Invalid arrivals');
      for (final entry in value.entries) {
        if (entry.key is String && entry.value is int) seen[entry.key as String] = entry.value as int;
      }
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final result = <String, int>{};
    var changed = !exists;
    for (final item in items) {
      final key = ContainerPaths.current.stableKey(item.nzbPath);
      if (!seen.containsKey(key)) {
        seen[key] = exists ? now : 0;
        changed = true;
      }
      result[item.nzbPath] = seen[key]!;
    }
    if (changed) {
      final temp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
      await temp.writeAsString(jsonEncode(seen), flush: true);
      await temp.rename(file.path);
    }
    return result;
  }

  Future<Set<String>> loadFavorites() async {
    if (directory == null) {
      final p = await ProfileSync.shared.profile();
      if (p != null) return (await ProfileSync.shared.read(p, 'favorite')).whereType<String>().toSet();
    }
    final dir = await libraryDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}favorites.json');
    if (!await file.exists()) return <String>{};
    Object? value;
    try {
      value = jsonDecode(await file.readAsString());
    } catch (_) {
      // Keep the unreadable file for manual recovery instead of silently
      // overwriting it with an empty list on the next toggle.
      try {
        await file.copy(
          '${file.path}.corrupt-${DateTime.now().millisecondsSinceEpoch}',
        );
      } catch (_) {}
      return <String>{};
    }
    if (value is! List) return <String>{};
    // Path-based keys (`favorite:movie:<path>`) follow an iOS container move.
    final paths = ContainerPaths.current;
    const prefix = 'favorite:movie:';
    return {
      for (final key in value.whereType<String>())
        if (key.startsWith(prefix))
          '$prefix${paths.rebase(key.substring(prefix.length)) ?? key.substring(prefix.length)}'
        else
          key,
    };
  }

  Future<void> saveFavorites(Set<String> keys, {Set<String>? baseline}) async {
    if (directory == null) {
      final p = await ProfileSync.shared.profile();
      if (p != null) { await ProfileSync.shared.write(p, 'favorite', keys.toList(), baseline: baseline?.toList()); return; }
    }
    final dir = await libraryDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}favorites.json');
    final temp = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    await temp.writeAsString(jsonEncode(keys.toList()), flush: true);
    await temp.rename(file.path);
  }

  Future<List<LocalLibraryItem>> _scanAll() async {
    final seen = <String>{};
    final items = <LocalLibraryItem>[
      ...await _scanDirectory(
        await libraryDirectory(),
        imported: true,
        seen: seen,
      ),
    ];
    if (supportsSyncFolder) {
      try {
        items.addAll(
          await _scanDirectory(
            await syncFolder(),
            imported: false,
            seen: seen,
            recursive: true,
            stableOnly: true,
          ),
        );
      } catch (_) {
        // A temporary inbox failure must not hide the imported library.
      }
    }
    for (final folder in await loadFolders()) {
      final dir = Directory(folder);
      if (!await dir.exists()) continue;
      items.addAll(
        await _scanDirectory(dir, imported: false, folder: folder, seen: seen),
      );
    }
    _lastSeenPaths = seen;
    final hidden = await _hiddenCopies();
    return items.where((item) => !hidden.contains(item.nzbPath)).toList();
  }

  Set<String>? _lastSeenPaths;

  static const _snapshotFile = 'catalog_snapshot_v1.json';

  /// Last successfully scanned catalog, for an instant first frame. Returns
  /// an empty list when there is none or it cannot be read. The caller must
  /// still run [scan] to pick up changes.
  Future<List<LocalLibraryItem>> loadSnapshot() async {
    if (cloudOnly) {
      await ResolutionObservations.shared.load();
      return _cloudItems(const []);
    }
    try {
      final file = File(
        '${(await libraryDirectory()).path}${Platform.pathSeparator}$_snapshotFile',
      );
      if (!await file.exists()) return const [];
      final text = await file.readAsString();
      final decoded = text.length > 256 * 1024
          ? await jsonDecodeOffThread(text)
          : jsonDecode(text);
      if (decoded is! Map ||
          decoded['version'] != _releaseParserVersion ||
          decoded['items'] is! List) {
        return const [];
      }
      final paths = ContainerPaths.current;
      final items = <LocalLibraryItem>[];
      for (final raw in decoded['items'] as List) {
        if (raw is! Map ||
            raw['nzbPath'] is! String ||
            raw['releaseName'] is! String ||
            raw['title'] is! String ||
            raw['imported'] is! bool) {
          continue;
        }
        final path = raw['nzbPath'] as String;
        items.add(
          LocalLibraryItem(
            nzbPath: paths.rebase(path) ?? path,
            releaseName: raw['releaseName'] as String,
            title: raw['title'] as String,
            year: raw['year'] is int ? raw['year'] as int : null,
            imported: raw['imported'] as bool,
            folder: raw['folder'] is String ? raw['folder'] as String : null,
            tmdbId: raw['tmdbId'] is int ? raw['tmdbId'] as int : null,
            season: raw['season'] is int ? raw['season'] as int : null,
            episode: raw['episode'] is int ? raw['episode'] as int : null,
            episodeTitle: raw['episodeTitle'] is String
                ? raw['episodeTitle'] as String
                : null,
          ),
        );
      }
      return items;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveSnapshot(List<LocalLibraryItem> items) async {
    try {
      final file = File(
        '${(await libraryDirectory()).path}${Platform.pathSeparator}$_snapshotFile',
      );
      final payload = {
        'version': _releaseParserVersion,
        'items': [
          for (final i in items)
            {
              'nzbPath': i.nzbPath,
              'releaseName': i.releaseName,
              'title': i.title,
              'year': i.year,
              'imported': i.imported,
              'folder': i.folder,
              'tmdbId': i.tmdbId,
              'season': i.season,
              'episode': i.episode,
              'episodeTitle': i.episodeTitle,
            },
        ],
      };
      final text = items.length > 2000
          ? await jsonEncodeOffThread(payload)
          : jsonEncode(payload);
      final temp = File(
        '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await temp.writeAsString(text, flush: true);
      await temp.rename(file.path);
    } catch (_) {
      // The snapshot is an optimisation only.
    }
  }

  LocalLibraryItem _cloudItem(CloudEntry entry, String path) {
    final resolved = resolveNzbTitle(fileName: entry.releaseName);
    final info = parseLibraryRelease(entry.releaseName);
    return LocalLibraryItem(
      nzbPath: path, releaseName: entry.releaseName,
      title: info.season != null ? (info.seriesTitle ?? '') : resolved.title,
      year: resolved.year, imported: false, tmdbId: info.tmdbId,
      season: info.season, episode: info.episode, episodeTitle: info.episodeTitle,
    );
  }

  Future<List<LocalLibraryItem>> _cloudItems(List<LocalLibraryItem> local) async {
    if (directory != null) return const [];
    try {
      final cloud = CloudLibrary.shared;
      final config = await cloud.config();
      final catalog = await cloud.cachedCatalog();
      if (config == null || catalog == null) return const [];
      final items = <LocalLibraryItem>[];
      // The path is stable even when the file has not been downloaded yet.
      if (catalog.entries.isEmpty) return items;
      // Compare exact byte hashes of both NZB and manifest. Do not fetch
      // remote objects, delete files or equate different release variants.
      final remoteSignatures = catalog.entries.map((e) => e.contentSignature).toSet();
      final localSignatures = <String>{};
      const batch = 8;
      for (var start = 0; start < local.length; start += batch) {
        final end = start + batch > local.length ? local.length : start + batch;
        final signatures = await Future.wait(local.sublist(start, end).map((item) async {
          try {
            return await _cachedSignature(File(item.nzbPath));
          } catch (_) {
            return null;
          }
        }));
        localSignatures.addAll(signatures.whereType<String>().where(remoteSignatures.contains));
      }
      final firstPath = await cloud.pathFor(config, catalog.entries.first);
      final parent = File(firstPath).parent.path;
      for (final entry in catalog.entries) {
        if (localSignatures.contains(entry.contentSignature)) continue;
        items.add(_cloudItem(entry, '$parent/${entry.id}.nzb'));
      }
      return items;
    } catch (_) {
      return const [];
    }
  }

  Future<List<LocalLibraryItem>> scan() async {
    if (cloudOnly) {
      await ResolutionObservations.shared.load();
      final items = [...await _cloudItems(const [])];
      items.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      return items;
    }
    final items = await _scanAll();
    final unique = <LocalLibraryItem>[];
    final groups = <String, List<LocalLibraryItem>>{};
    // Imported paths take precedence to keep existing playback history valid.
    items.sort(
      (a, b) => a.imported == b.imported
          ? a.nzbPath.compareTo(b.nzbPath)
          : (a.imported ? -1 : 1),
    );
    for (final item in items) {
      final candidates = groups.putIfAbsent(item.releaseName, () => []);
      var duplicate = false;
      for (final previous in candidates) {
        if (previous.imported == item.imported) continue;
        try {
          if (await _equivalent(File(previous.nzbPath), File(item.nzbPath))) {
            duplicate = true;
            break;
          }
        } catch (_) {
          /* Preserve unreadable candidates. */
        }
      }
      if (!duplicate) {
        candidates.add(item);
        unique.add(item);
      }
    }
    unique.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    // Forget cache records of files that no longer exist so the cache does
    // not grow forever with renamed/removed NZBs.
    final seen = _lastSeenPaths;
    if (seen != null) {
      final before = _readCache.length;
      _readCache.removeWhere((path, _) => !seen.contains(path));
      if (_readCache.length != before) _cacheDirty = true;
    }
    // Hide verified mirrors in the combined view; never delete from R2.
    final combined = [...unique, ...await _cloudItems(unique)];
    await _flushReadCache();
    await _saveSnapshot(unique);
    combined.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return combined;
  }

  Future<List<LocalLibraryItem>> _scanDirectory(
    Directory dir, {
    required bool imported,
    required Set<String> seen,
    String? folder,
    bool recursive = false,
    bool stableOnly = false,
  }) async {
    final items = <LocalLibraryItem>[];
    List<FileSystemEntity> entries;
    try {
      entries = await dir
          .list(recursive: recursive, followLinks: false)
          .toList();
    } catch (_) {
      return items;
    }
    // Names in this listing: lets the scan know which NZBs have a manifest
    // without one stat per file (case-insensitive, like APFS/NTFS defaults).
    final listed = <String>{
      for (final entry in entries)
        if (entry is File) entry.path.toLowerCase(),
    };
    final candidates = <File>[];
    for (final entry in entries) {
      if (entry is! File) continue;
      final path = entry.path;
      if (!path.toLowerCase().endsWith('.nzb')) continue;
      if (!seen.add(path)) continue;
      candidates.add(entry);
    }
    await _ensureReadCache();
    // Bounded parallel batches: file-system round trips overlap instead of
    // running one after another; order is preserved.
    const batch = 32;
    for (var start = 0; start < candidates.length; start += batch) {
      final chunk = candidates.sublist(
        start,
        start + batch > candidates.length ? candidates.length : start + batch,
      );
      final results = await Future.wait(
        chunk.map((file) async {
          try {
            if (stableOnly && !await _completeNzb(file)) {
              seen.remove(file.path);
              return null;
            }
            final sidecar = _sidecarFor(file.path).path.toLowerCase();
            return await _itemFor(
              file,
              imported: imported,
              folder: folder,
              sidecarExists: listed.contains(sidecar),
            );
          } catch (_) {
            // Tek bir bozuk dosya taramanın tamamını düşürmesin.
            return null;
          }
        }),
      );
      items.addAll(results.whereType<LocalLibraryItem>());
    }
    return items;
  }

  Future<LocalLibraryItem> _itemFor(
    File nzb, {
    required bool imported,
    String? folder,
    bool? sidecarExists,
  }) async {
    final record = await _cacheRecord(nzb, sidecarExists: sidecarExists);
    final saved = record['item'];
    if (saved is Map && record['parserVersion'] == _releaseParserVersion) {
      return LocalLibraryItem(
        nzbPath: nzb.path,
        imported: imported,
        folder: folder,
        releaseName: saved['releaseName'] as String,
        title: saved['title'] as String,
        year: saved['year'] as int?,
        tmdbId: saved['tmdbId'] as int?,
        season: saved['season'] as int?,
        episode: saved['episode'] as int?,
        episodeTitle: saved['episodeTitle'] as String?,
      );
    }
    final fileName = nzb.path.split(RegExp(r'[\\/]')).last;
    final sidecar = _sidecarFor(nzb.path);
    String? manifest;
    if (sidecarExists ?? await sidecar.exists()) {
      try {
        manifest = await sidecar.readAsString();
      } catch (_) {
        // Bozuk yan dosya: başlık NZB'nin kendisinden çözülür.
      }
    }
    String? head;
    if (manifest == null) head = await _readHead(nzb);
    final resolved = resolveNzbTitle(
      fileName: fileName,
      manifestJson: manifest,
      nzbHead: head,
    );
    final info = parseLibraryRelease(resolved.releaseName);
    final isEpisode = info.season != null;
    record['parserVersion'] = _releaseParserVersion;
    record['item'] = {
      'releaseName': resolved.releaseName,
      'title': isEpisode ? (info.seriesTitle ?? '') : resolved.title,
      'year': resolved.year,
      'tmdbId': info.tmdbId,
      'season': info.season,
      'episode': info.episode,
      'episodeTitle': info.episodeTitle,
    };
    _cacheDirty = true;
    return LocalLibraryItem(
      nzbPath: nzb.path,
      releaseName: resolved.releaseName,
      // Bölümde başlık dizinin adıdır (Reborn adlarında yok → boş).
      title: isEpisode ? (info.seriesTitle ?? '') : resolved.title,
      year: resolved.year,
      imported: imported,
      folder: folder,
      tmdbId: info.tmdbId,
      season: info.season,
      episode: info.episode,
      episodeTitle: info.episodeTitle,
    );
  }

  /// `film.nzb` → `film.manifest.json` (Reborn yan dosyası).
  static File _sidecarFor(String nzbPath) =>
      File('${nzbPath.substring(0, nzbPath.length - 4)}.manifest.json');

  Future<String?> _readHead(File file) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open();
      final bytes = await raf.read(_headBytes);
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return null;
    } finally {
      await raf?.close();
    }
  }

  /// Seçilen `.nzb` ve `.manifest.json` dosyalarını kitaplık klasörüne
  /// kopyalar; diğer dosyalar yok sayılır. Kopyalanan NZB sayısını döner.
  int lastSkippedDuplicates = 0;

  Future<List<File>> _importedNzbs(Directory dir) async {
    final files = await dir
        .list(followLinks: false)
        .where(
          (entry) => entry is File && entry.path.toLowerCase().endsWith('.nzb'),
        )
        .cast<File>()
        .toList();
    files.sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  // Compare every byte, not just the filename or TMDB ID.
  Future<bool> _sameBytes(File a, File b) async {
    if (await a.length() != await b.length()) return false;
    RandomAccessFile? left;
    RandomAccessFile? right;
    try {
      left = await a.open();
      right = await b.open();
      while (true) {
        final x = await left.read(65536);
        final y = await right.read(65536);
        if (!listEquals(x, y)) return false;
        if (x.isEmpty) return true;
      }
    } finally {
      await left?.close();
      await right?.close();
    }
  }

  Object? _canonicalJson(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return {for (final key in keys) key: _canonicalJson(value[key])};
    }
    if (value is List) return value.map(_canonicalJson).toList();
    return value;
  }

  Future<bool> _sameManifest(File a, File b) async {
    if (await _sameBytes(a, b)) return true;
    try {
      return jsonEncode(_canonicalJson(jsonDecode(await a.readAsString()))) ==
          jsonEncode(_canonicalJson(jsonDecode(await b.readAsString())));
    } catch (_) {
      return false;
    }
  }

  Future<bool> _equivalent(File a, File b) async {
    if (await _cachedFingerprint(a) != await _cachedFingerprint(b)) {
      return false;
    }
    final left = _sidecarFor(a.path);
    final right = _sidecarFor(b.path);
    final hasLeft = await left.exists();
    if (hasLeft != await right.exists()) return false;
    return !hasLeft || await _sameManifest(left, right);
  }

  Future<Map<String, List<File>>> _referenceIndex(Directory dir) async {
    final index = <String, List<File>>{};
    Future<void> add(File file) async {
      try {
        final key = await _cachedFingerprint(file);
        index.putIfAbsent(key, () => []).add(file);
      } catch (_) {
        /* Preserve unreadable files. */
      }
    }

    for (final file in await _importedNzbs(dir)) {
      await add(file);
    }
    if (supportsSyncFolder) {
      await for (final entity in (await syncFolder()).list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File &&
            entity.path.toLowerCase().endsWith('.nzb') &&
            await _completeNzb(entity)) {
          await add(entity);
        }
      }
    }
    return index;
  }

  /// [imported], when given, receives the library file each incoming NZB
  /// ended up as (lower-case stem → file), including existing duplicates.
  Future<int> importFiles(
    List<XFile> files, {
    Map<String, File>? imported,
  }) async {
    final dir = await libraryDirectory();
    final index = await _referenceIndex(dir);
    final retired = <String>{};
    for (final record in await _trashRecords()) {
      final data = record.data;
      try {
        final keeper = File(data['keeper'] as String);
        if (await _snapshotSignature(keeper) == data['keeperSignature']) {
          retired.add(data['signature'] as String);
        }
      } catch (_) {}
    }
    final rejectedStems = <String>{};
    final temp = await dir.createTemp('.import-');
    lastSkippedDuplicates = 0;
    var nzbs = 0;
    final destinations = <String, File>{};
    String nameOf(XFile file) => file.name.split(RegExp(r'[\\/]')).last.trim();
    try {
      for (final file in files) {
        final name = nameOf(file);
        if (!name.toLowerCase().endsWith('.nzb') || name.length <= 4) continue;
        final staged = File(
          '${temp.path}${Platform.pathSeparator}incoming.nzb',
        );
        await file.saveTo(staged.path);
        final reference = await _nzbFingerprint(staged);
        final candidates = index.putIfAbsent(reference, () => []);
        File? match;
        final expectedManifest =
            '${name.substring(0, name.length - 4)}.manifest.json'.toLowerCase();
        final manifests = files
            .where((entry) => nameOf(entry).toLowerCase() == expectedManifest)
            .toList();
        File? incomingSidecar;
        if (manifests.length == 1) {
          incomingSidecar = File(
            '${temp.path}${Platform.pathSeparator}incoming.manifest.json',
          );
          await manifests.single.saveTo(incomingSidecar.path);
        }
        final stemKey = name.substring(0, name.length - 4).toLowerCase();
        if (manifests.length <= 1 &&
            retired.contains(await _snapshotSignature(staged))) {
          rejectedStems.add(stemKey);
          lastSkippedDuplicates++;
          if (incomingSidecar != null) await incomingSidecar.delete();
          await staged.delete();
          continue;
        }
        for (final candidate in candidates) {
          // Same segment references are sufficient when neither copy has a
          // manifest; otherwise preserve edition metadata and avoid guessing.
          if (manifests.isEmpty &&
              await _sidecarFor(candidate.path).exists() &&
              candidate.path.split(Platform.pathSeparator).last != name) {
            continue;
          }
          if (manifests.isNotEmpty) {
            final existing = _sidecarFor(candidate.path);
            if (incomingSidecar == null ||
                !await existing.exists() ||
                !await _sameManifest(incomingSidecar, existing)) {
              continue;
            }
          }
          match = candidate;
          break;
        }
        if (incomingSidecar != null) await incomingSidecar.delete();
        final stem = name.substring(0, name.length - 4);
        if (match != null) {
          lastSkippedDuplicates++;
          destinations[stem.toLowerCase()] = match;
          await staged.delete();
          continue;
        }
        var target = File('${dir.path}${Platform.pathSeparator}$name');
        var suffix = 2;
        while (await target.exists() ||
            await _sidecarFor(target.path).exists()) {
          target = File(
            '${dir.path}${Platform.pathSeparator}$stem ($suffix).nzb',
          );
          suffix++;
        }
        await staged.rename(target.path);
        candidates.add(target);
        destinations[stem.toLowerCase()] = target;
        nzbs++;
      }
      for (final file in files) {
        final name = nameOf(file);
        if (!name.toLowerCase().endsWith('.manifest.json')) continue;
        final stem = name.substring(0, name.length - '.manifest.json'.length);
        if (rejectedStems.contains(stem.toLowerCase())) continue;
        final target =
            destinations[stem.toLowerCase()] ??
            File('${dir.path}${Platform.pathSeparator}$stem.nzb');
        if (!await target.exists() ||
            !target.path.startsWith('${dir.path}${Platform.pathSeparator}')) {
          continue;
        }
        final sidecar = _sidecarFor(target.path);
        if (!await sidecar.exists()) await file.saveTo(sidecar.path);
      }
      await _flushReadCache();
      imported?.addAll(destinations);
      return nzbs;
    } finally {
      await temp.delete(recursive: true);
    }
  }

  // Compare complete segment references, not XML formatting, subjects or dates.
  // File boundaries, segment numbers, byte counts and message IDs are retained.
  Future<String> _nzbFingerprint(File file) async {
    final String text;
    try {
      text = await file.readAsString();
    } catch (_) {
      return 'raw:${await sha256.bind(file.openRead()).first}';
    }
    // Season packs can be several MB of XML: parse them off the UI isolate.
    final segments = text.length > 64 * 1024
        ? await runOffThread(nzbSegmentFingerprint, text)
        : nzbSegmentFingerprint(text);
    return segments ?? 'raw:${await sha256.bind(file.openRead()).first}';
  }

  Future<String> _snapshotSignature(File file) async {
    final sidecar = _sidecarFor(file.path);
    final nzb = await sha256.bind(file.openRead()).first;
    final manifest = await sidecar.exists()
        ? (await sha256.bind(sidecar.openRead()).first).toString()
        : '-';
    return '$nzb|$manifest';
  }

  int? _manifestVideoSize(Object? value, String releaseName) {
    if (value is! Map || value['files'] is! List) return null;
    int? size;
    for (final entry in value['files'] as List) {
      if (entry is! Map) continue;
      final raw =
          (entry['original_name'] ?? entry['publish_name'] ?? entry['path'])
              ?.toString();
      if (raw == null) continue;
      final name = raw.split(RegExp(r'[\\/]')).last.trim();
      if (name != releaseName) continue;
      final n = entry['size'];
      if (n is! num || !n.isFinite || n <= 0) continue;
      if (size == null || n.toInt() > size) size = n.toInt();
    }
    return size;
  }

  // A probable duplicate must have the complete original video name, including
  // edition/technical tags. Never compare only a title, TMDB ID or resolution.
  // Different exact byte sizes (when known) are protected separately below.
  String? _technicalKey(LocalLibraryItem item, int? size) {
    final name = item.releaseName.trim();
    final lower = name.toLowerCase();
    if (item.tmdbId == null &&
        (item.title.trim().isEmpty || item.year == null)) {
      return null;
    }
    if (!RegExp(
          r'\b(2160p|4k|uhd|1080[pi]|720p|480p|576p)\b',
        ).hasMatch(lower) ||
        !RegExp(r'\b(hevc|avc|[xh][ ._-]?26[45]|av1|vp9)\b').hasMatch(lower) ||
        !RegExp(
          r'\b(eac3|ac3|aac|dts|truehd|flac|opus|ddp)\b',
        ).hasMatch(lower) ||
        !RegExp(r'\b\d+ch\b').hasMatch(lower) ||
        !RegExp(r'\[(?:[a-z]{2,3})(?:\s*,\s*[a-z]{2,3})*\]').hasMatch(lower) ||
        (size == null &&
            !RegExp(
              r'\(\d+(?:[.,]\d+)?\s*(?:[gmk]b?|[gmk]ib)\)',
              caseSensitive: false,
            ).hasMatch(lower))) {
      return null;
    }
    final id =
        item.tmdbId?.toString() ?? '${item.title.toLowerCase()}|${item.year}';
    return jsonEncode([
      item.isEpisode ? 'tv' : 'movie',
      id,
      item.season,
      item.episode,
      lower.replaceAll(RegExp(r'\s+'), ' '),
    ]);
  }

  Future<_CleanupSnapshot> _cleanupSnapshot(LocalLibraryItem item) async {
    final file = File(item.nzbPath);
    final sidecar = _sidecarFor(file.path);
    String? manifestKey;
    int? size;
    if (await sidecar.exists()) {
      final bytes = await sidecar.readAsBytes();
      manifestKey = 'raw:${sha256.convert(bytes)}';
      try {
        final decoded = jsonDecode(utf8.decode(bytes));
        manifestKey =
            'json:${sha256.convert(utf8.encode(jsonEncode(_canonicalJson(decoded))))}';
        size = _manifestVideoSize(decoded, item.releaseName);
      } catch (_) {
        /* Unreadable metadata is not inferred. */
      }
    }
    return _CleanupSnapshot(
      item,
      await _nzbFingerprint(file),
      await _snapshotSignature(file),
      manifestKey,
      size,
      _technicalKey(item, size),
    );
  }

  bool _exactCompatible(_CleanupSnapshot keeper, _CleanupSnapshot copy) {
    final a = keeper.item;
    final b = copy.item;
    if (a.isEpisode != b.isEpisode ||
        a.season != b.season ||
        a.episode != b.episode ||
        (a.tmdbId != null && b.tmdbId != null && a.tmdbId != b.tmdbId)) {
      return false;
    }
    if (keeper.manifestKey == copy.manifestKey) return true;
    // Keep richer metadata when only one copy has a manifest.
    return keeper.manifestKey != null &&
        copy.manifestKey == null &&
        a.releaseName == b.releaseName;
  }

  Future<LibraryDuplicatePlan> analyzeDuplicates({
    Set<String> preferredPaths = const {},
  }) async {
    final items = await _scanAll();
    final snapshots = <_CleanupSnapshot>[];
    for (final item in items) {
      try {
        snapshots.add(await _cleanupSnapshot(item));
      } catch (_) {
        /* A file that cannot be read is never a cleanup candidate. */
      }
    }
    snapshots.sort((a, b) {
      final ah = preferredPaths.contains(a.item.nzbPath);
      final bh = preferredPaths.contains(b.item.nzbPath);
      if (ah != bh) return ah ? -1 : 1;
      if ((a.manifestKey != null) != (b.manifestKey != null)) {
        return a.manifestKey != null ? -1 : 1;
      }
      if (a.item.imported != b.item.imported) return a.item.imported ? -1 : 1;
      return a.item.nzbPath.compareTo(b.item.nzbPath);
    });
    final exactGroups = <String, List<_CleanupSnapshot>>{};
    final survivors = <_CleanupSnapshot>[];
    final choices = <_DuplicateChoice>[];
    var protectedHistory = 0;
    for (final candidate in snapshots) {
      final group = exactGroups.putIfAbsent(candidate.reference, () => []);
      _CleanupSnapshot? keeper;
      for (final other in group) {
        if (_exactCompatible(other, candidate)) {
          keeper = other;
          break;
        }
      }
      if (keeper != null && !preferredPaths.contains(candidate.item.nzbPath)) {
        choices.add(_DuplicateChoice(candidate, keeper, exact: true));
      } else {
        if (keeper != null) protectedHistory++;
        group.add(candidate);
        survivors.add(candidate);
      }
    }
    final technical = <String, List<_CleanupSnapshot>>{};
    for (final candidate in survivors) {
      final key = candidate.technicalKey;
      if (key != null) technical.putIfAbsent(key, () => []).add(candidate);
    }
    for (final group in technical.values) {
      if (group.length < 2) continue;
      // A rounded filename size must never bridge two distinct known byte sizes.
      if (group.map((c) => c.videoSize).whereType<int>().toSet().length > 1) {
        continue;
      }
      final keeper = group.first;
      for (final candidate in group.skip(1)) {
        if (preferredPaths.contains(candidate.item.nzbPath)) {
          protectedHistory++;
          continue;
        }
        choices.add(_DuplicateChoice(candidate, keeper, exact: false));
      }
    }
    final alreadySelected = choices.map((c) => c.copy.item.nzbPath).toSet();
    final sizeGroups = <String, List<_CleanupSnapshot>>{};
    for (final candidate in survivors) {
      if (candidate.technicalKey == null ||
          alreadySelected.contains(candidate.item.nzbPath)) {
        continue;
      }
      final key = candidate.technicalKey!.replaceAll(
        RegExp(
          r'\(\d+(?:[.,]\d+)?\s*(?:[gmk]b?|[gmk]ib)\)',
          caseSensitive: false,
        ),
        '',
      );
      sizeGroups.putIfAbsent(key, () => []).add(candidate);
    }
    for (final group in sizeGroups.values) {
      if (group.length < 2) continue;
      // Preserve the history-preferred ordering; only otherwise favor the larger known size.
      group.sort((a, b) {
        final ah = preferredPaths.contains(a.item.nzbPath);
        final bh = preferredPaths.contains(b.item.nzbPath);
        if (ah != bh) return ah ? -1 : 1;
        return (b.videoSize ?? 0).compareTo(a.videoSize ?? 0);
      });
      final keeper = group.first;
      for (final candidate in group.skip(1)) {
        if (preferredPaths.contains(candidate.item.nzbPath)) {
          protectedHistory++;
          continue;
        }
        if (candidate.technicalKey == keeper.technicalKey &&
            (candidate.videoSize == null ||
                keeper.videoSize == null ||
                candidate.videoSize == keeper.videoSize)) {
          continue;
        }
        choices.add(
          _DuplicateChoice(
            candidate,
            keeper,
            exact: false,
            differentSize: true,
          ),
        );
      }
    }
    return LibraryDuplicatePlan._(snapshots.length, protectedHistory, choices);
  }

  Future<Directory> _cleanupTrash() async {
    final dir = Directory(
      '${(await libraryDirectory()).path}${Platform.pathSeparator}cleanup_trash',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<List<({Directory dir, Map<String, dynamic> data})>>
  _trashRecords() async {
    final result = <({Directory dir, Map<String, dynamic> data})>[];
    await for (final entity in (await _cleanupTrash()).list(
      followLinks: false,
    )) {
      if (entity is! Directory) continue;
      try {
        final data = jsonDecode(
          await File(
            '${entity.path}${Platform.pathSeparator}record.json',
          ).readAsString(),
        );
        if (data is Map<String, dynamic> &&
            data['original'] is String &&
            data['signature'] is String &&
            data['imported'] is bool) {
          // Records written before an iOS container move hold stale absolute
          // paths; rebase them so restore/hide keep working after updates.
          final paths = ContainerPaths.current;
          for (final field in const ['original', 'keeper']) {
            final value = data[field];
            if (value is String) data[field] = paths.rebase(value) ?? value;
          }
          result.add((dir: entity, data: data));
        }
      } catch (_) {
        /* Never delete unknown trash records. */
      }
    }
    return result;
  }

  Future<int> cleanupTrashCount() async => (await _trashRecords()).length;

  Future<Set<String>> _hiddenCopies() async {
    final hidden = <String>{};
    for (final record in await _trashRecords()) {
      final data = record.data;
      if (data['imported'] != false ||
          data['keeper'] is! String ||
          data['keeperSignature'] is! String) {
        continue;
      }
      try {
        final original = File(data['original'] as String);
        final keeper = File(data['keeper'] as String);
        // If either source changes or the kept copy disappears, show it again.
        if (await _cachedSignature(original) == data['signature'] &&
            await _cachedSignature(keeper) == data['keeperSignature']) {
          hidden.add(original.path);
        }
      } catch (_) {
        /* A missing/replaced source must not stay hidden. */
      }
    }
    return hidden;
  }

  Future<LibraryCleanupResult> applyDuplicateCleanup(
    LibraryDuplicatePlan plan, {
    required bool exact,
    required bool probable,
    bool differentSize = false,
  }) async {
    final selected = <String, _DuplicateChoice>{
      for (final choice in plan._choices)
        if (choice.exact
            ? exact
            : (choice.differentSize ? differentSize : probable))
          choice.copy.item.nzbPath: choice,
    };
    var moved = 0;
    var hidden = 0;
    var skipped = 0;
    final trash = await _cleanupTrash();
    final library = await libraryDirectory();
    for (final choice in selected.values) {
      final copy = choice.copy;
      var keeper = choice.keeper;
      final visited = <String>{copy.item.nzbPath};
      while (selected.containsKey(keeper.item.nzbPath) &&
          visited.add(keeper.item.nzbPath)) {
        keeper = selected[keeper.item.nzbPath]!.keeper;
      }
      if (visited.contains(keeper.item.nzbPath)) {
        skipped++;
        continue;
      }
      final source = File(copy.item.nzbPath);
      final sidecar = _sidecarFor(source.path);
      Directory? entry;
      var recordWritten = false;
      try {
        if (await _snapshotSignature(source) != copy.signature ||
            await _snapshotSignature(File(keeper.item.nzbPath)) !=
                keeper.signature) {
          skipped++;
          continue;
        }
        if (copy.item.imported && source.parent.path != library.path) {
          skipped++;
          continue;
        }
        entry = await trash.createTemp('copy-');
        final path = entry.path;
        await File('$path${Platform.pathSeparator}record.json').writeAsString(
          jsonEncode({
            'original': source.path,
            'keeper': keeper.item.nzbPath,
            'signature': copy.signature,
            'keeperSignature': keeper.signature,
            'imported': copy.item.imported,
            'createdAt': DateTime.now().toIso8601String(),
            'exact': choice.exact,
          }),
          flush: true,
        );
        recordWritten = true;
        if (!copy.item.imported) {
          // Never modify an external/synchronized original. Only hide it.
          hidden++;
          continue;
        }
        if (await sidecar.exists()) {
          await sidecar.rename(
            '$path${Platform.pathSeparator}content.manifest.json',
          );
        }
        await source.rename('$path${Platform.pathSeparator}content.nzb');
        moved++;
      } catch (_) {
        skipped++;
        // Preserve the record and any already moved files for recovery.
        if (entry != null && !recordWritten) {
          try {
            await entry.delete(recursive: true);
          } catch (_) {}
        } else if (entry != null && recordWritten && copy.item.imported) {
          try {
            final saved = File(
              '${entry.path}${Platform.pathSeparator}content.manifest.json',
            );
            final savedNzb = File(
              '${entry.path}${Platform.pathSeparator}content.nzb',
            );
            if (!await savedNzb.exists() && await source.exists()) {
              if (await saved.exists() && !await sidecar.exists()) {
                await saved.rename(sidecar.path);
              }
              if (!await saved.exists()) await entry.delete(recursive: true);
            }
          } catch (_) {
            /* Leave recoverable files in trash. */
          }
        }
      }
    }
    return LibraryCleanupResult(moved: moved, hidden: hidden, skipped: skipped);
  }

  // Restore every recoverable copy without overwriting existing files.
  Future<int> restoreCleanupTrash() async {
    final library = await libraryDirectory();
    var restored = 0;
    for (final record in await _trashRecords()) {
      try {
        final data = record.data;
        if (data['imported'] == false) {
          await record.dir.delete(recursive: true);
          restored++;
          continue;
        }
        final original = File(data['original'] as String);
        if (original.parent.path != library.path ||
            !original.path.toLowerCase().endsWith('.nzb')) {
          continue;
        }
        final sidecar = _sidecarFor(original.path);
        final nzb = File(
          '${record.dir.path}${Platform.pathSeparator}content.nzb',
        );
        final manifest = File(
          '${record.dir.path}${Platform.pathSeparator}content.manifest.json',
        );
        if (await nzb.exists() &&
            await FileSystemEntity.type(original.path, followLinks: false) !=
                FileSystemEntityType.notFound) {
          continue;
        }
        if (await manifest.exists() &&
            await FileSystemEntity.type(sidecar.path, followLinks: false) !=
                FileSystemEntityType.notFound) {
          continue;
        }
        if (!await nzb.exists() && !await original.exists()) continue;
        if (await manifest.exists()) await manifest.rename(sidecar.path);
        if (await nzb.exists()) await nzb.rename(original.path);
        await record.dir.delete(recursive: true);
        restored++;
      } catch (_) {
        /* Keep unresolved conflicts recoverable. */
      }
    }
    return restored;
  }

  // Backward-compatible exact cleanup API; now reversible as well.
  Future<int> cleanDuplicates({bool preview = true}) async {
    final plan = await analyzeDuplicates();
    if (preview) return plan.exactCount;
    final result = await applyDuplicateCleanup(
      plan,
      exact: true,
      probable: false,
    );
    return result.moved + result.hidden;
  }

  /// İçe aktarılmış bir öğeyi (ve yan dosyasını) siler. Dış klasörlerdeki
  /// dosyalara dokunulmaz.
  Future<void> remove(LocalLibraryItem item) async {
    if (!item.imported) return;
    final nzb = File(item.nzbPath);
    final sidecar = _sidecarFor(item.nzbPath);
    if (await nzb.exists()) await nzb.delete();
    if (await sidecar.exists()) await sidecar.delete();
  }
}

/// Compare fresh byte hashes against the current catalog. No network writes,
/// no deletion outside the two app-owned directories, no traversal of links.
/// Keep history references, unmatched files, and unreadable files.
Future<({int removed, int retained, int failed})> removeCatalogMatchedLocalCopies({
  required Directory imported,
  required Directory inbox,
  required Set<String> signatures,
  required bool Function(String path) protected,
}) async {
  var removed = 0;
  var retained = 0;
  var failed = 0;
  for (final (root, recursive) in [(imported, false), (inbox, true)]) {
    if (await FileSystemEntity.type(root.path, followLinks: false) !=
        FileSystemEntityType.directory) continue;
    final files = await root.list(recursive: recursive, followLinks: false)
        .where((e) => e is File && e.path.toLowerCase().endsWith('.nzb'))
        .cast<File>().toList();
    for (final file in files) {
      if (protected(file.path)) { retained++; continue; }
      try {
        final side = File('${file.path.substring(0, file.path.length - 4)}.manifest.json');
        final ownType = await FileSystemEntity.type(file.path, followLinks: false);
        final sideType = await FileSystemEntity.type(side.path, followLinks: false);
        if (ownType != FileSystemEntityType.file ||
            (sideType != FileSystemEntityType.file &&
             sideType != FileSystemEntityType.notFound)) {
          retained++; continue;
        }
        final ownStamp = await file.stat();
        final sideStamp = sideType == FileSystemEntityType.file ? await side.stat() : null;
        final nzb = await sha256.bind(file.openRead()).first;
        final manifest = sideStamp == null ? '-' :
            (await sha256.bind(side.openRead()).first).toString();
        if (!signatures.contains('$nzb|$manifest')) { retained++; continue; }
        final ownNow = await file.stat();
        final sideNow = await side.stat();
        if (ownNow.type != FileSystemEntityType.file ||
            ownNow.size != ownStamp.size || ownNow.modified != ownStamp.modified ||
            ownNow.changed != ownStamp.changed ||
            (sideStamp == null ? sideNow.type != FileSystemEntityType.notFound :
             sideNow.type != FileSystemEntityType.file || sideNow.size != sideStamp.size ||
             sideNow.modified != sideStamp.modified || sideNow.changed != sideStamp.changed)) {
          retained++; continue;
        }
        // Recheck links immediately before deleting; do not touch unrelated files.
        if (await FileSystemEntity.type(file.path, followLinks: false) != FileSystemEntityType.file ||
            await FileSystemEntity.type(side.path, followLinks: false) != sideType) {
          retained++; continue;
        }
        await file.delete();
        if (sideStamp != null) await side.delete();
        removed++;
      } catch (_) { failed++; }
    }
  }
  return (removed: removed, retained: retained, failed: failed);
}

/// Segment-level identity of an NZB: file boundaries, segment numbers, byte
/// counts and message IDs, independent of XML formatting, subjects or dates.
/// Returns null when [xml] is not a complete NZB (callers then fall back to
/// a raw byte hash). Pure and isolate-safe.
String? nzbSegmentFingerprint(String xml) {
  try {
    final doc = XmlDocument.parse(xml);
    final root = doc.rootElement;
    if (root.name.local != 'nzb') throw const FormatException('Not NZB');
    final files = root.childElements
        .where((e) => e.name.local == 'file')
        .toList();
    if (files.isEmpty) throw const FormatException('No files');
    final fileKeys = <String>[];
    for (final element in files) {
      final containers = element.childElements
          .where((e) => e.name.local == 'segments')
          .toList();
      if (containers.length != 1) {
        throw const FormatException('Incomplete segments');
      }
      final parts = <int, List<Object>>{};
      for (final part in containers.single.childElements) {
        final number = int.tryParse(part.getAttribute('number') ?? '');
        final bytes = int.tryParse(part.getAttribute('bytes') ?? '');
        var message = part.innerText.trim();
        if (message.startsWith('<') && message.endsWith('>')) {
          message = message.substring(1, message.length - 1);
        }
        if (part.name.local != 'segment' ||
            number == null ||
            number <= 0 ||
            bytes == null ||
            bytes <= 0 ||
            message.isEmpty ||
            parts.containsKey(number)) {
          throw const FormatException('Incomplete segments');
        }
        parts[number] = [number, bytes, message];
      }
      if (parts.isEmpty) throw const FormatException('No segments');
      final numbers = parts.keys.toList()..sort();
      fileKeys.add(jsonEncode([for (final number in numbers) parts[number]]));
    }
    fileKeys.sort();
    return 'segments:${sha256.convert(utf8.encode(jsonEncode(fileKeys)))}';
  } catch (_) {
    return null;
  }
}
