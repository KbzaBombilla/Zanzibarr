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
    return LocalLibraryItem(
      nzbPath: nzb.path,
      releaseName: resolved.releaseName,
      title: resolved.title,
      year: resolved.year,
      imported: imported,
      folder: folder,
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
  Future<int> importFiles(List<XFile> files) async {
    final dir = await libraryDirectory();
    var nzbs = 0;
    for (final file in files) {
      final name = file.name.split(RegExp(r'[\\/]')).last.trim();
      if (name.isEmpty || name == '.' || name == '..') continue;
      final lower = name.toLowerCase();
      final isNzb = lower.endsWith('.nzb');
      final isManifest = lower.endsWith('.manifest.json');
      if (!isNzb && !isManifest) continue;
      if (lower == _foldersFile) continue;
      await file.saveTo('${dir.path}${Platform.pathSeparator}$name');
      if (isNzb) nzbs++;
    }
    return nzbs;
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
