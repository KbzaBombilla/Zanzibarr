import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:image/image.dart' as img;

import '../storage/container_paths.dart';
import '../storage/off_thread.dart';
import 'media_preferences.dart';
import '../accounts/profile_sync.dart';

// The real secure store is shared across tabs. Injected stores can be
// independent (e.g. test fixtures or separate storage backends), and a
// pending write in one must not block unrelated stores.
final Object _secureHistoryScope = Object();
final Expando<Future<void>> _historyMutationTails = Expando();

Future<void> _serializedHistoryMutation(
  PlayerPreferenceStorage storage,
  Future<void> Function() operation,
) {
  if (storage is ProfilePlaybackStorage) {
    return storage.withScope(() => _serializedHistoryMutationInner(storage, operation));
  }
  return _serializedHistoryMutationInner(storage, operation);
}

Future<void> _serializedHistoryMutationInner(PlayerPreferenceStorage storage, Future<void> Function() operation) {
  final scope = storage is ProfilePlaybackStorage
      ? ProfilePlaybackStorage.shared
      : storage is FlutterSecurePlayerPreferenceStorage
          ? _secureHistoryScope
          : storage;
  final previous = _historyMutationTails[scope];
  final next = previous == null
      ? Future<void>.sync(operation)
      : previous.then<void>((_) => operation(),
          onError: (Object _, StackTrace __) => operation());
  _historyMutationTails[scope] = next;
  return next.whenComplete(() {
    if (identical(_historyMutationTails[scope], next)) {
      _historyMutationTails[scope] = null;
    }
  });
}

/// Rewrites NZB paths stored before an iOS container move (app update or
/// reinstall over the existing app) so history keeps pointing at the same
/// files. Entries whose file exists are returned unchanged.
Future<List<T>> _rebaseEntries<T>(
  List<T> entries,
  String Function(T) pathOf,
  T Function(T, String) withPath,
) async {
  if (entries.isEmpty) return entries;
  final paths = ContainerPaths.current;
  if (paths.roots.isEmpty) return entries;
  return [
    for (final entry in entries)
      await () async {
        final stored = pathOf(entry);
        final resolved = await paths.resolveExisting(stored);
        return resolved == stored ? entry : withPath(entry, resolved);
      }(),
  ];
}

/// Bir medyanın izleme geçmişi kaydı: son konum ve toplam süre.
///
/// Kayıtlar [PlaybackHistoryStore] içinde JSON listesi olarak saklanır.
/// Kaydın kimliği `(nzbPath, entryKey)` çiftidir: çok parçalı (sezon
/// paketi gibi) NZB'lerde her bölüm kendi kaydını taşır; tek adaylı
/// NZB'lerde `entryKey` null'dır (eski kayıtlarla uyumlu).
class PlaybackHistoryEntry {
  const PlaybackHistoryEntry({
    required this.nzbPath,
    required this.title,
    required this.positionSeconds,
    required this.durationSeconds,
    required this.updatedAtMs,
    this.entryKey,
  });

  /// Geçmiş kaydının kimliği: NZB'nin dosya yolu (yerel depoda kalır).
  final String nzbPath;

  /// Çok parçalı NZB'de oynatılan bölümün seçici anahtarı (ör.
  /// `rar:show.s01e02`); tek adaylı NZB'lerde null. Aynı NZB'nin
  /// bölümleri birbirinin konumunu ezmesin diye kimliğin parçasıdır.
  final String? entryKey;

  /// Kartlarda gösterilen ad (video dosya adı).
  final String title;

  final double positionSeconds;
  final double durationSeconds;
  final int updatedAtMs;

  /// İzleme sona erdiyse (son ~%3) kayıt tutulmaz; baştan başlatılır.
  bool get isCompleted =>
      durationSeconds > 0 && positionSeconds >= durationSeconds * 0.97;

  /// 0–1 arası izleme ilerlemesi; süre bilinmiyorsa 0.
  double get progress => durationSeconds > 0
      ? (positionSeconds / durationSeconds).clamp(0.0, 1.0)
      : 0;

  Duration get position =>
      Duration(milliseconds: (positionSeconds * 1000).round());

  Map<String, Object> toJson() => <String, Object>{
    'nzbPath': nzbPath,
    'entryKey': ?entryKey,
    'title': title,
    'positionSeconds': positionSeconds,
    'durationSeconds': durationSeconds,
    'updatedAtMs': updatedAtMs,
  };

  static PlaybackHistoryEntry? fromJson(Object? value) {
    if (value is! Map) return null;
    final path = value['nzbPath'];
    final title = value['title'];
    final position = value['positionSeconds'];
    final duration = value['durationSeconds'];
    final updatedAt = value['updatedAtMs'];
    if (path is! String || path.isEmpty) return null;
    if (title is! String) return null;
    if (position is! num || duration is! num || updatedAt is! num) {
      return null;
    }
    final entryKey = value['entryKey'];
    return PlaybackHistoryEntry(
      nzbPath: path,
      entryKey: entryKey is String && entryKey.isNotEmpty ? entryKey : null,
      title: title,
      positionSeconds: position.toDouble(),
      durationSeconds: duration.toDouble(),
      updatedAtMs: updatedAt.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PlaybackHistoryEntry &&
      nzbPath == other.nzbPath &&
      entryKey == other.entryKey &&
      title == other.title &&
      positionSeconds == other.positionSeconds &&
      durationSeconds == other.durationSeconds &&
      updatedAtMs == other.updatedAtMs;

  @override
  int get hashCode => Object.hash(
    nzbPath,
    entryKey,
    title,
    positionSeconds,
    durationSeconds,
    updatedAtMs,
  );
}

/// İzlenmiş bölüm kaydı: bir NZB'deki (ör. sezon paketi) adayın uçtan uca
/// izlendiğini belgeler. "İzlemeye devam et" kartından farklı olarak tamamlanan
/// kayıtlar geçmişte tutulmaz; bu depo yalnızca seçicide "izlendi" işareti ve
/// sıradaki izlenmedik bölümün bulunması içindir.
class WatchedEpisodeEntry {
  const WatchedEpisodeEntry({
    required this.nzbPath,
    required this.entryKey,
    required this.title,
    required this.watchedAtMs,
  });

  /// Kaydın kimliği: NZB dosya yolu + adayın seçici anahtarı.
  final String nzbPath;
  final String entryKey;

  /// Kartlarda/tanıda kullanılan görünen ad (video dosya adı).
  final String title;
  final int watchedAtMs;

  Map<String, Object> toJson() => <String, Object>{
    'nzbPath': nzbPath,
    'entryKey': entryKey,
    'title': title,
    'watchedAtMs': watchedAtMs,
  };

  static WatchedEpisodeEntry? fromJson(Object? value) {
    if (value is! Map) return null;
    final path = value['nzbPath'];
    final entryKey = value['entryKey'];
    final title = value['title'];
    final watchedAt = value['watchedAtMs'];
    if (path is! String || path.isEmpty) return null;
    if (entryKey is! String || entryKey.isEmpty) return null;
    if (title is! String) return null;
    if (watchedAt is! num) return null;
    return WatchedEpisodeEntry(
      nzbPath: path,
      entryKey: entryKey,
      title: title,
      watchedAtMs: watchedAt.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WatchedEpisodeEntry &&
      nzbPath == other.nzbPath &&
      entryKey == other.entryKey &&
      title == other.title &&
      watchedAtMs == other.watchedAtMs;

  @override
  int get hashCode => Object.hash(nzbPath, entryKey, title, watchedAtMs);
}

/// Durable watched episodes, ordered newest first, independent of resume history.
class WatchedEpisodeStore {
  WatchedEpisodeStore({PlayerPreferenceStorage? storage})
    : _storage = storage ?? ProfilePlaybackStorage.shared;

  final PlayerPreferenceStorage _storage;

  static const storageKey = 'zanzibarr.watched_episodes.v1';
  // Watched state is not a recent-history list: never evict old episodes.
  static final changes = ValueNotifier<int>(0);
  static const singleEpisodeKey = 'marea:single';

  Future<List<WatchedEpisodeEntry>> load() async {
    final encoded = await _storage.read(storageKey);
    if (encoded == null || encoded.isEmpty) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map) return const [];
      final list = decoded['entries'];
      if (list is! List) return const [];
      final entries = [
        for (final item in list) ?WatchedEpisodeEntry.fromJson(item),
      ];
      return _rebaseEntries(
        entries,
        (e) => e.nzbPath,
        (e, path) => WatchedEpisodeEntry(
          nzbPath: path,
          entryKey: e.entryKey,
          title: e.title,
          watchedAtMs: e.watchedAtMs,
        ),
      );
    } on FormatException {
      return const [];
    }
  }

  /// Verilen NZB'ye ait izlenmiş aday anahtarları.
  Future<Set<String>> watchedKeys(String nzbPath) async {
    final keys = <String>{};
    for (final entry in await load()) {
      if (entry.nzbPath == nzbPath) keys.add(entry.entryKey);
    }
    return keys;
  }

  /// Upsert a watched episode without evicting older records.
  Future<void> add(WatchedEpisodeEntry entry) {
    return _serializedHistoryMutation(_storage, () async {
      final entries = List.of(await load());
      entries.removeWhere(
        (existing) =>
            existing.nzbPath == entry.nzbPath &&
            existing.entryKey == entry.entryKey,
      );
      entries.insert(0, entry);
      await _write(entries);
    });
  }

  /// Kaydı siler; [entryKey] verilmezse NZB'nin tüm bölüm kayıtları düşer.
  Future<void> remove(String nzbPath, {String? entryKey}) {
    return _serializedHistoryMutation(_storage, () async {
      final entries = List.of(await load());
      entries.removeWhere(
        (existing) =>
            existing.nzbPath == nzbPath &&
            (entryKey == null || existing.entryKey == entryKey),
      );
      await _write(entries);
    });
  }

  /// Update all versions of a library episode (or a whole series) atomically.
  Future<void> setPathsWatched(Map<String, String> paths, {required bool watched}) {
    return _serializedHistoryMutation(_storage, () async {
      final entries = List.of(await load());
      if (watched) {
        final existing = entries.map((e) => e.nzbPath).toSet();
        final now = DateTime.now().millisecondsSinceEpoch;
        entries.insertAll(0, [
          for (final item in paths.entries)
            if (!existing.contains(item.key))
              WatchedEpisodeEntry(nzbPath: item.key, entryKey: singleEpisodeKey,
                  title: item.value, watchedAtMs: now),
        ]);
      } else {
        entries.removeWhere((e) => paths.containsKey(e.nzbPath));
      }
      await _write(entries);
    });
  }

  Future<void> _write(List<WatchedEpisodeEntry> entries) async {
    await _storage.write(storageKey, jsonEncode(<String, Object>{
      'version': 1,
      'entries': [for (final item in entries) item.toJson()],
    }));
    changes.value++;
  }
}

/// İzleme geçmişini güvenli depoda (şifreli) tutar; en güncel kayıt başta
/// olacak şekilde sıralıdır ve liste [_maxEntries] ile sınırlanır.
class PlaybackHistoryStore {
  PlaybackHistoryStore({PlayerPreferenceStorage? storage})
    : _storage = storage ?? ProfilePlaybackStorage.shared;

  final PlayerPreferenceStorage _storage;
  static final changes = ValueNotifier<int>(0);

  static const storageKey = 'zanzibarr.playback_history.v1';
  static const _maxEntries = 25;

  Future<List<PlaybackHistoryEntry>> load() async {
    final encoded = await _storage.read(storageKey);
    if (encoded == null || encoded.isEmpty) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map) return const [];
      final list = decoded['entries'];
      if (list is! List) return const [];
      final entries = [
        for (final item in list) ?PlaybackHistoryEntry.fromJson(item),
      ];
      return _rebaseEntries(
        entries,
        (e) => e.nzbPath,
        (e, path) => PlaybackHistoryEntry(
          nzbPath: path,
          entryKey: e.entryKey,
          title: e.title,
          positionSeconds: e.positionSeconds,
          durationSeconds: e.durationSeconds,
          updatedAtMs: e.updatedAtMs,
        ),
      );
    } on FormatException {
      return const [];
    }
  }

  Future<PlaybackHistoryEntry?> entryFor(
    String nzbPath, {
    String? entryKey,
  }) async {
    final entries = await load();
    for (final entry in entries) {
      if (entry.nzbPath == nzbPath && entry.entryKey == entryKey) return entry;
    }
    return null;
  }

  /// Kaydı ekler veya günceller; tamamlanmış içerik listeden düşer.
  ///
  /// Bölüm anahtarlı ilk kayıt, aynı NZB'nin anahtarsız (eski sürümden
  /// kalan, tüm paket için tek) kaydını da süpürür — yoksa ana ekranda
  /// hedefi artık bulunamayan hayalet bir kart kalırdı.
  Future<void> save(PlaybackHistoryEntry entry) {
    return _serializedHistoryMutation(_storage, () async {
      final entries = List.of(await load());
      entries.removeWhere(
        (e) =>
            e.nzbPath == entry.nzbPath &&
            (e.entryKey == entry.entryKey ||
                (entry.entryKey != null && e.entryKey == null)),
      );
      if (!entry.isCompleted) entries.insert(0, entry);
      if (entries.length > _maxEntries) {
        entries.removeRange(_maxEntries, entries.length);
      }
      await _storage.write(
        storageKey,
        jsonEncode(<String, Object>{
          'version': 1,
          'entries': [for (final e in entries) e.toJson()],
        }),
      );
      changes.value++;
    });
  }

  Future<void> removePaths(Set<String> paths) {
    return _serializedHistoryMutation(_storage, () async {
      final entries = (await load()).where((e) => !paths.contains(e.nzbPath)).toList();
      await _storage.write(storageKey, jsonEncode(<String, Object>{
        'version': 1,
        'entries': [for (final e in entries) e.toJson()],
      }));
      changes.value++;
    });
  }

  Future<void> remove(String nzbPath, {String? entryKey}) {
    return _serializedHistoryMutation(_storage, () async {
      final entries = List.of(await load());
      entries.removeWhere(
        (e) => e.nzbPath == nzbPath && e.entryKey == entryKey,
      );
      await _storage.write(
        storageKey,
        jsonEncode(<String, Object>{
          'version': 1,
          'entries': [for (final e in entries) e.toJson()],
        }),
      );
      changes.value++;
    });
  }
}

/// Private, best-effort resume thumbnails. Never stores frames in the keychain.
///
/// Files are keyed by a container-independent identity of the NZB path (see
/// [ContainerPaths.stableKey]) so an iOS container move does not orphan
/// them. Thumbnails written by earlier builds (keyed by the absolute path)
/// are still read as a fallback.
class PlaybackThumbnailStore {
  static const _maxFiles = 60;

  static Future<String?> _profileScope() async {
    final p = await ProfileSync.shared.profile();
    return p == null ? null : sha256.convert(utf8.encode(jsonEncode([p.session.endpoint.origin, p.id]))).toString();
  }

  static Future<Directory> _dir(String? scope) async {
    final root = await getApplicationSupportDirectory();
    final dir = Directory('${root.path}/resume_thumbnails_v1${scope == null ? '' : '/$scope'}');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static String _name(String path, String? entryKey) =>
      '${sha256.convert(utf8.encode(jsonEncode([path, entryKey])))}.jpg';

  static Future<File> _file(String path, String? entryKey, String? scope) async {
    final paths = ContainerPaths.current;
    final dir = await _dir(scope);
    return File(
      '${dir.path}/${_name('stable:${paths.stableKey(path)}', entryKey)}',
    );
  }

  static Future<File> _legacyFile(String path, String? entryKey) async =>
      File('${(await _dir(null)).path}/${_name(path, entryKey)}');

  static Future<Uint8List?> load(String path, String? entryKey) async {
    try {
      final scope = await _profileScope();
      final file = await _file(path, entryKey, scope);
      if (await file.exists()) return await file.readAsBytes();
      if (scope != null) return null;
      final legacy = await _legacyFile(path, entryKey);
      if (await legacy.exists()) return await legacy.readAsBytes();
    } catch (_) {}
    return null;
  }

  /// Removes the thumbnail of a history entry the user dismissed.
  static Future<void> delete(String path, String? entryKey) async {
    final scope = await _profileScope();
    for (final file in [
      await _file(path, entryKey, scope),
      if (scope == null) await _legacyFile(path, entryKey),
    ]) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }

  static Future<void> save(
    String path,
    String? entryKey,
    Uint8List image,
  ) async {
    if (image.isEmpty || image.length > 16 * 1024 * 1024) return;
    final scope = await _profileScope();
    // Player screenshots are full resolution (4K ≈ 1–3 MB); cards show them
    // at most ~780 px wide. Shrink off the UI thread, keep the original if
    // decoding fails.
    if (image.length > 96 * 1024) {
      image = await runOffThread(shrinkThumbnail, image) ?? image;
    }
    if (image.length > 4 * 1024 * 1024) return;
    final file = await _file(path, entryKey, scope);
    final temp = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    await temp.writeAsBytes(image, flush: true);
    await temp.rename(file.path);
    // Bound the thumbnail store independently of history records.
    final files = await file.parent
        .list()
        .where((e) => e is File && e.path.endsWith('.jpg'))
        .cast<File>()
        .toList();
    if (files.length > _maxFiles) {
      final dated = <({File file, DateTime modified})>[];
      for (final f in files) {
        try {
          dated.add((file: f, modified: await f.lastModified()));
        } catch (_) {}
      }
      dated.sort((a, b) => b.modified.compareTo(a.modified));
      for (final old in dated.skip(_maxFiles)) {
        try {
          await old.file.delete();
        } catch (_) {}
      }
    }
  }
}

/// Width of stored "continue watching" frames.
const thumbnailWidth = 640;

/// Re-encodes a JPEG/PNG frame at [thumbnailWidth] px (JPEG, quality 82).
/// Returns null when the bytes cannot be decoded. Pure and top-level so it
/// can run in a background isolate.
Uint8List? shrinkThumbnail(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final resized = decoded.width > thumbnailWidth
        ? img.copyResize(
            decoded,
            width: thumbnailWidth,
            interpolation: img.Interpolation.average,
          )
        : decoded;
    return Uint8List.fromList(img.encodeJpg(resized, quality: 82));
  } catch (_) {
    return null;
  }
}
