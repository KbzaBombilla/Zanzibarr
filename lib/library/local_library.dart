import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../metadata/metadata_service.dart';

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
  });

  final String key;

  /// Addan çıkarılan dizi adı; Reborn bölüm adlarında yoktur (boş kalır),
  /// o zaman ad TMDB'den gelir.
  final String title;
  final int? tmdbId;

  /// Sezon ve bölüm numarasına göre sıralı.
  final List<LocalLibraryItem> episodes;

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

final _tmdbIdPattern = RegExp(r'tmdb(?:id)?[=:-](\d+)', caseSensitive: false);

/// "S01E04" ya da "01x04"; önünde harf/rakam olmamalı ("1920x1080" değil).
final _episodePattern = RegExp(
  r'(?:^|[^0-9a-z])(?:s(\d{1,2})[ ._-]?e(\d{1,3})|(\d{1,2})x(\d{2,3}))'
  r'(?![0-9])',
  caseSensitive: false,
);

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
  final match = _episodePattern.firstMatch(release);
  if (match == null) {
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
  final before = release.substring(0, match.start);
  var seriesTitle = MetadataService.parseRelease(before).title;
  seriesTitle = seriesTitle.replaceAll(RegExp(r'[\s\-]+$'), '').trim();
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

/// NZB kitaplığı: uygulamanın kendi klasörüne içe aktarılan NZB'ler ve
/// (Windows/Linux'ta) kullanıcının eklediği dış klasörler.
///
/// Öğeler saklanmaz, her seferinde klasörler taranarak üretilir; yalnızca
/// dış klasörlerin listesi `folders.json`'da tutulur.
class LocalLibraryStore {
  LocalLibraryStore({this.directory});

  /// Testlerde geçici kök; null ise uygulama destek dizini.
  final Directory? directory;

  static const _dirName = 'nzb_library';
  static const _foldersFile = 'folders.json';
  static const _headBytes = 16 * 1024;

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
    await file.writeAsString(jsonEncode(folders), flush: true);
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
  Future<List<LocalLibraryItem>> scan() async {
    final seen = <String>{};
    final items = <LocalLibraryItem>[
      ...await _scanDirectory(
        await libraryDirectory(),
        imported: true,
        seen: seen,
      ),
    ];
    for (final folder in await loadFolders()) {
      final dir = Directory(folder);
      if (!await dir.exists()) continue;
      items.addAll(
        await _scanDirectory(dir, imported: false, folder: folder, seen: seen),
      );
    }
    items.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return items;
  }

  Future<List<LocalLibraryItem>> _scanDirectory(
    Directory dir, {
    required bool imported,
    required Set<String> seen,
    String? folder,
  }) async {
    final items = <LocalLibraryItem>[];
    List<FileSystemEntity> entries;
    try {
      entries = await dir.list(followLinks: false).toList();
    } catch (_) {
      return items;
    }
    for (final entry in entries) {
      if (entry is! File) continue;
      final path = entry.path;
      if (!path.toLowerCase().endsWith('.nzb')) continue;
      if (!seen.add(path)) continue;
      // Tek bir bozuk dosya taramanın tamamını düşürmesin.
      try {
        items.add(await _itemFor(entry, imported: imported, folder: folder));
      } catch (_) {
        // Okunamayan dosya atlanır.
      }
    }
    return items;
  }

  Future<LocalLibraryItem> _itemFor(
    File nzb, {
    required bool imported,
    String? folder,
  }) async {
    final fileName = nzb.path.split(RegExp(r'[\\/]')).last;
    final sidecar = _sidecarFor(nzb.path);
    String? manifest;
    if (await sidecar.exists()) {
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
    final files = await dir.list(followLinks: false)
        .where((entry) => entry is File && entry.path.toLowerCase().endsWith('.nzb'))
        .cast<File>().toList();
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

  Future<Map<int, List<File>>> _sizeIndex(Directory dir) async {
    final index = <int, List<File>>{};
    for (final file in await _importedNzbs(dir)) {
      index.putIfAbsent(await file.length(), () => []).add(file);
    }
    return index;
  }

  Future<int> importFiles(List<XFile> files) async {
    final dir = await libraryDirectory();
    final index = await _sizeIndex(dir);
    final temp = await dir.createTemp('.import-');
    lastSkippedDuplicates = 0;
    var nzbs = 0;
    final destinations = <String, File>{};
    String nameOf(XFile file) => file.name.split(RegExp(r'[\\/]')).last.trim();
    try {
      for (final file in files) {
        final name = nameOf(file);
        if (!name.toLowerCase().endsWith('.nzb') || name.length <= 4) continue;
        final staged = File('${temp.path}${Platform.pathSeparator}incoming.nzb');
        await file.saveTo(staged.path);
        final size = await staged.length();
        final candidates = index.putIfAbsent(size, () => []);
        File? match;
        // Same bytes alone are insufficient when a different name or sidecar
        // may carry edition information. Only skip an exact same-name import
        // with no incoming manifest; other copies can be reviewed explicitly.
        final incomingManifest = files.any((entry) => nameOf(entry).toLowerCase() ==
            '${name.substring(0, name.length - 4)}.manifest.json'.toLowerCase());
        for (final candidate in candidates) {
          if (incomingManifest ||
              candidate.path.split(Platform.pathSeparator).last != name) continue;
          if (await _sameBytes(staged, candidate)) { match = candidate; break; }
        }
        final stem = name.substring(0, name.length - 4);
        if (match != null) {
          lastSkippedDuplicates++;
          destinations[stem.toLowerCase()] = match;
          await staged.delete();
          continue;
        }
        var target = File('${dir.path}${Platform.pathSeparator}$name');
        var suffix = 2;
        while (await target.exists() || await _sidecarFor(target.path).exists()) {
          target = File('${dir.path}${Platform.pathSeparator}$stem ($suffix).nzb');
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
        final target = destinations[stem.toLowerCase()] ??
            File('${dir.path}${Platform.pathSeparator}$stem.nzb');
        if (!await target.exists()) continue;
        final sidecar = _sidecarFor(target.path);
        if (!await sidecar.exists()) await file.saveTo(sidecar.path);
      }
      return nzbs;
    } finally {
      await temp.delete(recursive: true);
    }
  }

  // Only private imported files are candidates; external folders are untouched.
  // Conflicting manifests are retained to avoid losing distinct metadata.
  Future<int> cleanDuplicates({bool preview = true}) async {
    final dir = await libraryDirectory();
    final index = await _sizeIndex(dir);
    var count = 0;
    for (final files in index.values) {
      final withManifest = <File>[];
      final withoutManifest = <File>[];
      for (final file in files) {
        (await _sidecarFor(file.path).exists() ? withManifest : withoutManifest).add(file);
      }
      final keep = <File>[];
      for (final file in [...withManifest, ...withoutManifest]) {
        File? duplicateOf;
        final sidecar = _sidecarFor(file.path);
        for (final candidate in keep) {
          if (!await _sameBytes(file, candidate)) continue;
          final other = _sidecarFor(candidate.path);
          final hasSidecar = await sidecar.exists();
          if (hasSidecar != await other.exists()) continue;
          if (hasSidecar && !await _sameBytes(sidecar, other)) continue;
          final first = await _itemFor(file, imported: true);
          final second = await _itemFor(candidate, imported: true);
          if (first.releaseName != second.releaseName) continue;
          duplicateOf = candidate;
          break;
        }
        if (duplicateOf == null) {
          keep.add(file);
          continue;
        }
        if (!preview) {
          await file.delete();
          if (await sidecar.exists()) await sidecar.delete();
        }
        count++;
      }
    }
    return count;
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
