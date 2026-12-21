import 'package:flutter/material.dart';

import '../library/local_library.dart';
import '../library/version_info.dart';
import 'up_next_overlay.dart';

/// A short-lived handoff between a library series detail and a single player
/// route. Pack-internal queues take precedence. No persistent global queue.
class LibraryEpisodeRun {
  LibraryEpisodeRun(this.path, this.nextLabel);
  final String path;
  final String? nextLabel;
  String? _preparedPath;

  /// Cloud entries use a virtual catalog path until their NZB is materialized.
  /// Only this run's prepared path is accepted; unrelated players cannot advance it.
  void bindPreparedPath(String localPath) => _preparedPath = localPath;
  bool matchesPath(String candidate) => candidate == path || candidate == _preparedPath;
  bool advance = false;
  bool _offered = false;
  static LibraryEpisodeRun? active;

  static bool contains(String path) => active?.matchesPath(path) == true;

  static String? nextLabelFor(String path) =>
      contains(path) ? active?.nextLabel : null;

  static bool advanceFromPlayer(String path) {
    final run = active;
    if (run == null || !run.matchesPath(path) || run.nextLabel == null) return false;
    run.advance = true;
    return true;
  }

  static Future<bool> offer(BuildContext context, String path) async {
    final run = active;
    if (run == null || !run.matchesPath(path) || run._offered ||
        run.nextLabel == null || ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    run._offered = true;
    final result = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, _) => UpNextOverlay(
        entryName: run.nextLabel!,
        onPlayNow: () => Navigator.of(dialogContext).pop(true),
        onCancel: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    if (!identical(active, run) || result != true) return false;
    run.advance = true;
    return true;
  }
}

/// Find the next chapter when opening directly from Continue Watching.
/// Only match a known series; never jump over unavailable episodes.
/// Cross-season auto-advance in this fallback requires known season metadata,
/// which is not available here. The series detail handles season boundaries.
LocalLibraryItem? nextFromLibrarySnapshot(
  List<LocalLibraryItem> library, String path,
) {
  final current = library.where((item) => item.nzbPath == path).firstOrNull;
  if (current == null || !current.isEpisode ||
      (current.tmdbId == null && current.title.trim().isEmpty)) return null;
  final matching = library.where((item) => item.isEpisode &&
      (current.tmdbId != null
          ? item.tmdbId == current.tmdbId
          : item.tmdbId == null &&
              item.title.toLowerCase() == current.title.toLowerCase()));
  final next = nextLibraryEpisode(matching, current)
      .where((item) => item.season == current.season).toList();
  if (next.isEmpty) return null;
  final currentRank = VersionInfo.parse(current.releaseName).rank;
  return next.firstWhere(
      (item) => VersionInfo.parse(item.releaseName).rank == currentRank,
      orElse: () => next.first);
}
