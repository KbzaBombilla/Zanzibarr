import 'movie_progress.dart';

/// State of one film inside a saga.
enum SagaFilmState { unavailable, pending, started, watched }

class SagaFilm {
  const SagaFilm(this.id, this.state,
      {this.inLibrary = true, this.progress = 0, this.updatedAtMs = 0});
  final int id;

  /// A copy can be played now (a film seen earlier may have left the library).
  final bool inLibrary;
  final SagaFilmState state;

  /// 0–1, only meaningful for [SagaFilmState.started].
  final double progress;
  final int updatedAtMs;
  bool get available => inLibrary;
}

enum SagaStage { notStarted, inProgress, availableDone, complete }

/// Progress of a saga, by TMDB identity (never by file): the 1080p and 4K
/// copies of a film count once. Series (negative ids) carry no film state
/// and are left out of the percentages.
class SagaProgress {
  SagaProgress._(this.films);

  factory SagaProgress.compute(
    List<int> order,
    Set<int> availableIds,
    Map<String, MovieProgressEntry> progress,
  ) {
    final seen = <int>{};
    final films = <SagaFilm>[];
    for (final id in order) {
      if (id <= 0 || !seen.add(id)) continue;
      final entry = progress['tmdb:$id'];
      final state = !availableIds.contains(id)
          // A film seen before it left the library still counts as seen.
          ? (entry?.watched == true ? SagaFilmState.watched : SagaFilmState.unavailable)
          : entry == null
              ? SagaFilmState.pending
              : entry.watched
                  ? SagaFilmState.watched
                  : entry.started
                      ? SagaFilmState.started
                      : SagaFilmState.pending;
      films.add(SagaFilm(id, state, inLibrary: availableIds.contains(id),
          progress: entry?.progress ?? 0, updatedAtMs: entry?.updatedAtMs ?? 0));
    }
    return SagaProgress._(films);
  }

  final List<SagaFilm> films;

  int get total => films.length;
  int get available => films.where((f) => f.available).length;
  int get watched => films.where((f) => f.state == SagaFilmState.watched).length;
  int get watchedAvailable => films
      .where((f) => f.available && f.state == SagaFilmState.watched)
      .length;

  /// Share of the whole collection seen (0–1).
  double get sagaFraction => total == 0 ? 0 : watched / total;

  /// Share of the films you can play now that you have seen (0–1).
  double get availableFraction => available == 0 ? 0 : watchedAvailable / available;

  SagaStage get stage {
    if (total > 0 && watched == total) return SagaStage.complete;
    if (available > 0 && films.where((f) => f.available)
        .every((f) => f.state == SagaFilmState.watched)) {
      return SagaStage.availableDone;
    }
    if (films.any((f) => f.state == SagaFilmState.watched ||
        f.state == SagaFilmState.started)) {
      return SagaStage.inProgress;
    }
    return SagaStage.notStarted;
  }

  /// What «Continuar» opens: the most recently started film, otherwise the
  /// first available film not yet seen, in the chosen order.
  SagaFilm? get next {
    final started = films.where((f) => f.state == SagaFilmState.started).toList()
      ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    if (started.isNotEmpty) return started.first;
    for (final film in films) {
      if (film.state == SagaFilmState.pending) return film;
    }
    return null;
  }

  /// Minutes left among available films not seen yet; null when a runtime
  /// is unknown (better nothing than a wrong figure).
  int? remainingMinutes(int? Function(int id) runtime) {
    var total = 0.0;
    for (final film in films) {
      if (film.state != SagaFilmState.pending && film.state != SagaFilmState.started) {
        continue;
      }
      final minutes = runtime(film.id);
      if (minutes == null || minutes <= 0) return null;
      total += film.state == SagaFilmState.started
          ? minutes * (1 - film.progress)
          : minutes;
    }
    return total.round();
  }
}
