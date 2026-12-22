import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Positive IDs are movies, negative IDs are TV shows: no collision.
class SagaDefinition {
  const SagaDefinition(this.id, this.name, this.mode, this.narrative, this.release);
  final String id, name, mode;
  final List<int> narrative, release;

  static List<SagaDefinition> parse(String json) {
    final raw = jsonDecode(json);
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is List && row.length >= 4 &&
            row[0] is String && row[1] is String && row[2] is String &&
            row[3] is List)
          SagaDefinition(row[0] as String, row[1] as String, row[2] as String,
            (row[3] as List).whereType<int>().where((x) => x != 0).toList(),
            (row.length > 4 && row[4] is List ? row[4] as List : row[3] as List)
              .whereType<int>().where((x) => x != 0).toList()),
    ];
  }
  static Future<List<SagaDefinition>> load() async {
    final json = await rootBundle.loadString('assets/marea_sagas.json');
    return compute(parse, json);
  }

  List<int> available(Set<int> ids, {bool releaseOrder = false}) =>
      (releaseOrder ? release : narrative).where(ids.contains).toSet().toList();
}

/// Only known film sagas and TMDB collections are shown. Cross-franchise
/// viewing guides are not collections; the curated entries below represent
/// individual film continuities and retain their useful viewing order.
const _canonicalSagaNames = <String, String>{
  'harry': 'Harry Potter',
  'avengers': 'Vengadores',
  'raimi': 'Spider-Man (Tobey Maguire)',
  'amazing': 'The Amazing Spider-Man',
  'spidermcu': 'Spider-Man (Tom Holland)',
  'spiderverse': 'Spider-Man: Spider-Verse',
  'starwars': 'Star Wars',
};

// Known one-to-one collection aliases. Spider-Man's mixed collection is
// deliberately not an alias: its separate continuities own their own IDs.
const _canonicalCollectionAliases = <String, String>{
  'harry': 'tmdb:1241',
  'avengers': 'tmdb:86311',
  'spiderverse': 'tmdb:573436',
  'starwars': 'tmdb:10',
};

bool _isTmdbCollection(String id) =>
    id.startsWith('tmdb:') &&
    (int.tryParse(id.substring(5)) ?? 0) > 0;

SagaDefinition _normalizeSaga(SagaDefinition saga) {
  final narrative = saga.narrative.where((id) => id > 0).toSet().toList();
  final members = narrative.toSet();
  final release = saga.release.where(members.contains).toSet().toList();
  release.addAll(narrative.where((id) => !release.contains(id)));
  return SagaDefinition(saga.id, saga.name, saga.mode, narrative, release);
}

/// Build a single non-overlapping set of real movie sagas, using TMDB movie
/// identity rather than translated titles or the current catalogue subset.
/// Do not edit the library or chop an official collection into an invented
/// remainder. If collections conflict, retain the canonical continuity or
/// the official collection with the most available films.
List<SagaDefinition> normalizeMovieSagas(
  Iterable<SagaDefinition> definitions, Set<int> availableIds,
) {
  final movies = availableIds.where((id) => id > 0).toSet();
  final byId = <String, SagaDefinition>{};
  for (final raw in definitions) {
    if (!_canonicalSagaNames.containsKey(raw.id) && !_isTmdbCollection(raw.id)) {
      continue;
    }
    final saga = _normalizeSaga(raw);
    final previous = byId[saga.id];
    byId[saga.id] = previous == null ? saga : _normalizeSaga(SagaDefinition(
      saga.id, previous.name, previous.mode,
      [...previous.narrative, ...saga.narrative],
      [...previous.release, ...saga.release],
    ));
  }
  final result = <SagaDefinition>[];
  final owned = <int>{};

  for (final name in _canonicalSagaNames.entries) {
    final saga = byId.remove(name.key);
    if (saga == null) continue;
    final alias = byId.remove(_canonicalCollectionAliases[name.key]);
    // The Star Wars guide includes unrelated series and spin-offs; use the
    // known film collection membership while preserving its narrative order.
    final official = alias?.narrative.toSet();
    final narrative = name.key == 'starwars' && official != null
        ? saga.narrative.where(official.contains).toList()
        : [...saga.narrative];
    if (alias != null) {
      narrative.addAll(alias.narrative.where((id) => !narrative.contains(id)));
    }
    final canonical = _normalizeSaga(SagaDefinition(
      saga.id, name.value, saga.mode, narrative,
      [...saga.release, ...?alias?.release],
    ));
    // Reserve identity even for a saga that does not yet have two local
    // movies, so a partial library cannot resurrect mixed Spider-Man groups.
    if (canonical.narrative.any(owned.contains)) continue;
    owned.addAll(canonical.narrative);
    if (canonical.available(movies).length >= 2) result.add(canonical);
  }

  final official = byId.values
      .where((saga) => _isTmdbCollection(saga.id) &&
          saga.available(movies).length >= 2)
      .toList()
    ..sort((a, b) {
      final coverage = b.available(movies).length.compareTo(a.available(movies).length);
      if (coverage != 0) return coverage;
      final size = b.narrative.length.compareTo(a.narrative.length);
      return size != 0 ? size : a.id.compareTo(b.id);
    });
  for (final saga in official) {
    if (saga.narrative.any(owned.contains)) continue;
    owned.addAll(saga.narrative);
    result.add(saga);
  }
  return result;
}

/// Monthly *estimate*: equal-weight daily observations of TMDB weekly charts.
/// Public chart IDs only; no viewing data or personal catalogue uploaded.
class MonthlyTrendEstimate {
  const MonthlyTrendEstimate(this.ids, this.days);
  final List<int> ids;
  final int days;

  static MonthlyTrendEstimate rank(Map<String, List<int>> observations) {
    final scores = <int, int>{};
    for (final day in observations.values) {
      final unique = day.where((id) => id > 0).toSet().take(100).toList();
      for (var i = 0; i < unique.length; i++) {
        scores.update(unique[i], (score) => score + 100 - i,
            ifAbsent: () => 100 - i);
      }
    }
    final ids = scores.keys.toList()..sort((a,b) {
      final score = scores[b]!.compareTo(scores[a]!);
      return score == 0 ? a.compareTo(b) : score;
    });
    return MonthlyTrendEstimate(ids, observations.length);
  }

  static Future<MonthlyTrendEstimate> load(
    Future<List<int>> Function() sample, {DateTime? now, Directory? directory}
  ) async {
    final today = (now ?? DateTime.now()).toIso8601String().substring(0,10);
    final month = today.substring(0,7);
    File? file;
    final observations = <String,List<int>>{};
    try {
      final dir = directory ?? await getApplicationSupportDirectory();
      if (!await dir.exists()) await dir.create(recursive: true);
      file = File('${dir.path}/marea_public_trends.json');
      if (await file.exists()) {
        final raw = jsonDecode(await file.readAsString());
        if (raw is Map) {
          for (final entry in raw.entries) {
            if (entry.key is String && (entry.key as String).startsWith(month)
                && entry.value is List) {
              observations[entry.key as String] =
                  (entry.value as List).whereType<int>().take(100).toList();
            }
          }
        }
      }
    } catch (_) {}
    if (!observations.containsKey(today)) {
      try {
        final ids = await sample();
        if (ids.isNotEmpty) {
          observations[today] = ids.take(100).toList();
          if (file != null) {
            final tmp = File('${file.path}.tmp');
            await tmp.writeAsString(jsonEncode(observations), flush: true);
            await tmp.rename(file.path);
          }
        }
      } catch (_) {}
    }
    return rank(observations);
  }
}
