import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../metadata/metadata_service.dart';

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

  String viewingNote(bool spanish) {
    if (id == 'mcu') return spanish
        ? 'Orden narrativo orientativo de películas del UCM. También puedes seguir su orden de estreno.'
        : 'Suggested MCU movie timeline. Release order is also available.';
    if (id == 'dc') return spanish
        ? 'Primero DCEU, después el nuevo DCU: son continuidades distintas. Liga de la Justicia cuenta una sola vez.'
        : 'DCEU first, then the new DCU: separate continuities. Justice League counts once.';
    return spanish ? 'Orden orientativo de las películas.' : 'Suggested movie order.';
  }

  List<int> available(Set<int> ids, {bool releaseOrder = false}) =>
      (releaseOrder ? release : narrative).where(ids.contains).toSet().toList();
}

/// A deliberately curated shelf of major cinematic franchises, rather than
/// every small TMDB collection. This single policy is shared by home and detail.
const _majorSagaNames = <String, String>{
  'mcu': 'Marvel — Universo cinematográfico',
  'harry': 'Harry Potter',
  'dc': 'Universo DC — DCEU y DCU',
  'starwars': 'Star Wars',
  'hobbitlotr': 'El Señor de los Anillos y El Hobbit',
  'tmdb:9485': 'Fast & Furious',
  'tmdb:295': 'Piratas del Caribe',
  'tmdb:328': 'Jurassic Park / World',
  'tmdb:87359': 'Misión imposible',
  'tmdb:404609': 'John Wick',
  'tmdb:84': 'Indiana Jones',
  'tmdb:131635': 'Los juegos del hambre',
  'tmdb:2344': 'Matrix',
  'tmdb:8650': 'Transformers',
  'tmdb:528': 'Terminator',
  'tmdb:313086': 'Expediente Warren',
  'tmdb:656': 'Saw',
  'tmdb:2602': 'Scream',
  'tmdb:8864': 'Destino final',
  'tmdb:91361': 'Halloween',
  'tmdb:9735': 'Viernes 13',
  'tmdb:8581': 'Pesadilla en Elm Street',
  'tmdb:8091': 'Alien',
  'tmdb:399': 'Depredador',
  'tmdb:1575': 'Rocky',
  'tmdb:5039': 'Rambo',
  'tmdb:10194': 'Toy Story',
  'tmdb:2150': 'Shrek',
  'tmdb:8354': 'Ice Age',
  'tmdb:230': 'El padrino',
  'tmdb:264': 'Regreso al futuro',
  'tmdb:8945': 'Mad Max',
  'tmdb:17255': 'Resident Evil',
  'tmdb:173710': 'El planeta de los simios (El origen)',
  'tmdb:31562': 'Bourne',
};

SagaDefinition _normalizeSaga(SagaDefinition saga) {
  final narrative = saga.narrative.where((id) => id > 0).toSet().toList();
  final members = narrative.toSet();
  final release = saga.release.where(members.contains).toSet().toList();
  release.addAll(narrative.where((id) => !release.contains(id)));
  return SagaDefinition(saga.id, saga.name, saga.mode, narrative, release);
}

/// Keep editorial membership and order authoritative; metadata collection
/// names and unrelated sub-sagas cannot override or expand these guides.
/// A major franchise may be incomplete locally, but never a two-film saga.
List<SagaDefinition> normalizeMovieSagas(
  Iterable<SagaDefinition> definitions, Set<int> availableIds,
) {
  final byId = <String, SagaDefinition>{};
  for (final raw in definitions) {
    if (_majorSagaNames.containsKey(raw.id)) {
      byId.putIfAbsent(raw.id, () => _normalizeSaga(raw));
    }
  }
  final result = <SagaDefinition>[];
  final owned = <int>{};
  for (final name in _majorSagaNames.entries) {
    final saga = byId[name.key];
    if (saga == null || saga.narrative.length < 3) continue;
    // Use the available Justice League cut without double-counting the story.
    final useSnyder = saga.id == 'dc' && !availableIds.contains(141052) &&
        availableIds.contains(791373);
    List<int> order(List<int> ids) => [
      for (final id in ids) if (useSnyder && id == 141052) 791373 else id,
    ];
    final curated = _normalizeSaga(SagaDefinition(
      saga.id, name.value, saga.mode, order(saga.narrative), order(saga.release),
    ));
    if (curated.narrative.any(owned.contains)) continue;
    owned.addAll(curated.narrative);
    if (curated.available(availableIds).length >= 2) result.add(curated);
  }
  return result;
}


/// Extend the curated major sagas only with verified TMDB collections of at
/// least three available movies. Do not duplicate any curated franchise or
/// infer a collection from a title/series name. Order by official release date.
List<SagaDefinition> withVerifiedMovieCollections(
  Iterable<SagaDefinition> definitions, Set<int> availableIds,
  Iterable<MediaMetadata> metadata,
) {
  final base = normalizeMovieSagas(definitions, availableIds);
  final reserved = <int>{
    for (final definition in definitions)
      if (_majorSagaNames.containsKey(definition.id)) ...definition.narrative,
    for (final definition in base) ...definition.narrative,
  };
  final groups = <int, Map<int, MediaMetadata>>{};
  for (final data in metadata) {
    final id = int.tryParse(data.tmdbId ?? '');
    final collection = data.collectionId;
    if (data.mediaType != 'movie' || id == null || !availableIds.contains(id) ||
        collection == null || collection <= 0 ||
        data.collectionName?.trim().isNotEmpty != true) continue;
    groups.putIfAbsent(collection, () => {})[id] = data;
  }
  final extra = <SagaDefinition>[];
  for (final group in groups.entries) {
    if (group.value.length < 3 || _majorSagaNames.containsKey('tmdb:${group.key}') ||
        group.value.keys.any(reserved.contains)) continue;
    final ordered = group.value.entries.toList()..sort((a,b) {
      final left = a.value.releaseDate ?? '${a.value.year ?? 9999}-01-01';
      final right = b.value.releaseDate ?? '${b.value.year ?? 9999}-01-01';
      final order = left.compareTo(right);
      return order == 0 ? a.key.compareTo(b.key) : order;
    });
    final ids = ordered.map((entry) => entry.key).toList();
    extra.add(SagaDefinition('tmdb:${group.key}', ordered.first.value.collectionName!,
      'release', ids, ids));
  }
  extra.sort((a,b) => a.name.compareTo(b.name));
  return [...base, ...extra];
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
