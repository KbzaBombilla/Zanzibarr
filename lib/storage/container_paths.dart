import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Survives iOS app-container moves.
///
/// iOS may move an app's data container (the UUID in
/// `/var/mobile/Containers/Data/Application/<UUID>/`) when the app is updated
/// or reinstalled over itself (e.g. with Sideloadly). Every absolute path that
/// was persisted before the move (history, favorites, cleanup records,
/// thumbnails) then points to a directory that no longer exists, although the
/// files themselves were carried over. [ContainerPaths] rebases such paths
/// onto the current container. It never touches files; it only rewrites
/// strings, and only when the stored path is missing and the rebased one
/// exists (see [resolveExisting]).
class ContainerPaths {
  ContainerPaths._(this.roots);

  /// Container-relative anchors, e.g. `/Library/Application Support` →
  /// current absolute path of that directory.
  final Map<String, String> roots;

  static ContainerPaths? _instance;
  static final ContainerPaths _empty = ContainerPaths._(const {});

  /// The paths resolved by [initialize], or a no-op instance before that
  /// (and in unit/widget tests, where `path_provider` has no platform side).
  /// Deliberately synchronous: stores must never wait on a platform channel
  /// just to read their own data.
  static ContainerPaths get current => _instance ?? _empty;

  /// Resolves the current container directories once. Called from `main()`
  /// before `runApp`; failures leave [current] as a no-op.
  static Future<ContainerPaths> initialize() async {
    final ready = _instance;
    if (ready != null) return ready;
    final roots = <String, String>{};
    try {
      roots[_supportAnchor] = (await getApplicationSupportDirectory()).path;
    } catch (_) {}
    try {
      roots[_documentsAnchor] = (await getApplicationDocumentsDirectory()).path;
    } catch (_) {}
    return _instance = ContainerPaths._(roots);
  }

  /// Test hook: install (or clear with null) the process-wide instance.
  static void debugOverride(ContainerPaths? paths) => _instance = paths;

  /// Test hook: explicit anchors → current directories.
  factory ContainerPaths.forTesting(Map<String, String> roots) =>
      ContainerPaths._(roots);

  static const _supportAnchor = '/Library/Application Support';
  static const _documentsAnchor = '/Documents';

  /// Rewrites [stored] onto the current container when it lives under one of
  /// the known anchors of a *different* container. Returns null when the path
  /// is not container-relative or already points at the current container.
  String? rebase(String stored) {
    final normalized = stored.replaceAll('\\', '/');
    for (final entry in roots.entries) {
      final current = entry.value.replaceAll('\\', '/');
      if (normalized == current || normalized.startsWith('$current/')) {
        return null;
      }
      final marker = '${entry.key}/';
      final index = normalized.indexOf(marker);
      if (index < 0) continue;
      final suffix = normalized.substring(index + marker.length);
      if (suffix.isEmpty) continue;
      return '${entry.value}${Platform.pathSeparator}'
          '${suffix.replaceAll('/', Platform.pathSeparator)}';
    }
    return null;
  }

  /// Returns [stored] when it exists; otherwise the rebased path when that
  /// exists; otherwise [stored] unchanged (callers keep their own fallback).
  Future<String> resolveExisting(String stored) async {
    if (roots.isEmpty) return stored;
    try {
      if (await FileSystemEntity.type(stored, followLinks: false) !=
          FileSystemEntityType.notFound) {
        return stored;
      }
      final rebased = rebase(stored);
      if (rebased != null &&
          await FileSystemEntity.type(rebased, followLinks: false) !=
              FileSystemEntityType.notFound) {
        return rebased;
      }
    } catch (_) {}
    return stored;
  }

  /// A container-independent identity for [path] (used for cache keys such
  /// as resume thumbnails): the part after a known anchor, prefixed with the
  /// anchor. Paths outside any anchor are returned unchanged.
  String stableKey(String path) {
    final normalized = path.replaceAll('\\', '/');
    for (final entry in roots.entries) {
      final current = entry.value.replaceAll('\\', '/');
      if (normalized.startsWith('$current/')) {
        return '${entry.key}/${normalized.substring(current.length + 1)}';
      }
      final marker = '${entry.key}/';
      final index = normalized.indexOf(marker);
      if (index >= 0) {
        return '${entry.key}/${normalized.substring(index + marker.length)}';
      }
    }
    return path;
  }
}
