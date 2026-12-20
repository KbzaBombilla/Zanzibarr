import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../accounts/profile_sync.dart';
import '../player/media_preferences.dart';
import 'local_library.dart';

/// Watch progress of a *movie*, keyed by its TMDB identity instead of the NZB
/// file: the 1080p and 4K copies of one film share it. Files without a TMDB
/// id get no identity (their resume history stays per file, as before).
class MovieProgressEntry {
  const MovieProgressEntry({
    required this.identity,
    required this.positionSeconds,
    required this.durationSeconds,
    required this.updatedAtMs,
    this.completed = false,
    this.manual,
  });

  final String identity;
  final double positionSeconds;
  final double durationSeconds;
  final int updatedAtMs;

  /// The player reached the end (or the ~3 % the player treats as the end).
  final bool completed;

  /// The viewer's own mark: true «vista», false «pendiente». Wins over
  /// playback; null means no manual mark.
  final bool? manual;

  /// Seen counts the credits as optional: 92 % or a finished playback.
  static const watchedFraction = 0.92;

  double get progress => durationSeconds > 0
      ? (positionSeconds / durationSeconds).clamp(0.0, 1.0)
      : 0;

  bool get watched =>
      manual ?? (completed || (durationSeconds > 0 && progress >= watchedFraction));

  /// Started and not seen, with something to resume.
  bool get started => !watched && positionSeconds >= 3 && durationSeconds > 0;

  MovieProgressEntry copyWith({
    double? positionSeconds,
    double? durationSeconds,
    int? updatedAtMs,
    bool? completed,
    bool? manual,
    bool clearManual = false,
  }) => MovieProgressEntry(
    identity: identity,
    positionSeconds: positionSeconds ?? this.positionSeconds,
    durationSeconds: durationSeconds ?? this.durationSeconds,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    completed: completed ?? this.completed,
    manual: clearManual ? null : (manual ?? this.manual),
  );

  Map<String, Object> toJson() => {
    'id': identity,
    'pos': positionSeconds,
    'dur': durationSeconds,
    'at': updatedAtMs,
    if (completed) 'done': true,
    'manual': ?manual,
  };

  static MovieProgressEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], pos = raw['pos'], dur = raw['dur'], at = raw['at'];
    if (id is! String || id.isEmpty || pos is! num || dur is! num || at is! num) {
      return null;
    }
    final manual = raw['manual'];
    return MovieProgressEntry(
      identity: id,
      positionSeconds: pos.toDouble(),
      durationSeconds: dur.toDouble(),
      updatedAtMs: at.toInt(),
      completed: raw['done'] == true,
      manual: manual is bool ? manual : null,
    );
  }
}

class MovieProgressStore {
  MovieProgressStore({PlayerPreferenceStorage? storage})
    : _storage = storage ?? ProfilePlaybackStorage.shared;

  final PlayerPreferenceStorage _storage;
  static const storageKey = 'marea.movie_progress.v1';
  static final changes = ValueNotifier<int>(0);
  static Future<void> _tail = Future.value();

  /// `tmdb:<id>` for an identified movie; null for episodes and unknowns.
  static String? identityFor(LocalLibraryItem? item) {
    if (item == null || item.isEpisode) return null;
    final id = item.tmdbId;
    return id == null || id <= 0 ? null : 'tmdb:$id';
  }

  /// Two files are the same cut when their lengths differ by at most
  /// 90 s or 1.5 %: a different edit (director's cut…) never inherits the
  /// position.
  static bool compatibleDurations(double a, double b) {
    if (a <= 0 || b <= 0) return false;
    final tolerance = (a > b ? a : b) * 0.015;
    return (a - b).abs() <= (tolerance > 90 ? tolerance : 90);
  }

  Future<Map<String, MovieProgressEntry>> load() async {
    try {
      final raw = await _storage.read(storageKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      final list = decoded is Map ? decoded['entries'] : null;
      if (list is! List) return {};
      final entries = <String, MovieProgressEntry>{};
      for (final item in list) {
        final entry = MovieProgressEntry.fromJson(item);
        if (entry != null) entries[entry.identity] = entry;
      }
      return entries;
    } catch (_) {
      return {};
    }
  }

  Future<void> _mutate(
    void Function(Map<String, MovieProgressEntry> entries) change,
  ) {
    final run = _tail.then((_) async {
      final entries = await load();
      change(entries);
      await _storage.write(storageKey, jsonEncode({
        'version': 1,
        'entries': [for (final e in entries.values) e.toJson()],
      }));
      changes.value++;
    });
    _tail = run.catchError((_) {});
    return run;
  }

  /// Playback report from the player. A finished run marks the film seen
  /// and clears the resume point; a manual «pendiente» is cleared by a new
  /// playback so the film shows its real progress again.
  Future<void> record(
    String identity, {
    required Duration position,
    required Duration duration,
    bool finished = false,
  }) => _mutate((entries) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final dur = duration.inMilliseconds / 1000;
    final done = finished ||
        (dur > 0 && position.inMilliseconds / 1000 >= dur * 0.97);
    final old = entries[identity];
    entries[identity] = MovieProgressEntry(
      identity: identity,
      positionSeconds: done ? 0 : position.inMilliseconds / 1000,
      durationSeconds: dur,
      updatedAtMs: now,
      completed: done || (old?.completed ?? false),
      manual: old?.manual == true ? true : null,
    );
  });

  /// «Marcar como vista / pendiente» from the saga or the movie page.
  Future<void> setWatched(String identity, bool watched) => _mutate((entries) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final old = entries[identity];
    entries[identity] = old == null
        ? MovieProgressEntry(identity: identity, positionSeconds: 0,
            durationSeconds: 0, updatedAtMs: now, manual: watched)
        : old.copyWith(
            manual: watched, updatedAtMs: now,
            // «Pendiente» also forgets the finished flag; the position stays.
            completed: watched ? old.completed : false,
          );
  });

  /// Where another copy of the same film was left, when the cut matches.
  Future<Duration?> resumeFor(String identity, Duration currentDuration) async {
    final entry = (await load())[identity];
    if (entry == null || !entry.started) return null;
    final current = currentDuration.inMilliseconds / 1000;
    if (!compatibleDurations(entry.durationSeconds, current)) return null;
    return Duration(milliseconds: (entry.positionSeconds * 1000).round());
  }
}
