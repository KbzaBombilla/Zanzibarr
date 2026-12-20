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
