import 'dart:convert';

import 'package:flutter/material.dart';

import '../library/local_library.dart';
import 'media_preferences.dart';
import '../storage/container_paths.dart';

/// User-marked introduction/recap interval. No content scanning or automatic
/// seek: the viewer explicitly chooses whether to skip on each episode.
class IntroRange {
  const IntroRange(this.start, this.end);
  final Duration start;
  final Duration end;

  bool get valid => start >= Duration.zero &&
      start <= const Duration(minutes: 10) &&
      end <= const Duration(minutes: 15) &&
      end - start >= const Duration(seconds: 2) &&
      end - start <= const Duration(minutes: 5);

  bool canSkip(Duration position, Duration duration) =>
      valid && duration > Duration.zero && end < duration &&
      position >= start && position < end;

  String encode() => jsonEncode([start.inMilliseconds, end.inMilliseconds]);

  static IntroRange? decode(String? raw) {
    if (raw == null) return null;
    try {
      final values = jsonDecode(raw);
      if (values is! List || values.length != 2 ||
          values[0] is! int || values[1] is! int) return null;
      final range = IntroRange(Duration(milliseconds: values[0] as int),
          Duration(milliseconds: values[1] as int));
      return range.valid ? range : null;
    } catch (_) { return null; }
  }

  /// Verified IDs share markers by season. When no ID exists, keep the marker
  /// local to the individual NZB rather than linking unrelated same-name shows.
  static String? scopeFor(LocalLibraryItem? item) {
    if (item == null || !item.isEpisode) return null;
    if (item.tmdbId != null) return 'tv:${item.tmdbId}:season:${item.season}';
    return 'file:${ContainerPaths.current.stableKey(item.nzbPath)}';
  }
}

class IntroMarkerController {
  IntroMarkerController(this.store);
  final MediaPreferencesStore store;
  String? scope;
  IntroRange? range;
  Duration? pendingStart;

  Future<void> load(LocalLibraryItem? item) async {
    final key = IntroRange.scopeFor(item);
    scope = key;
    pendingStart = null;
    range = null;
    if (key == null) return;
    try { range = IntroRange.decode(await store.loadIntroRange(key)); }
    catch (_) {}
  }

  void markStart(Duration position) {
    pendingStart = position;
  }

  Future<bool> markEnd(Duration position) async {
    final key = scope;
    final start = pendingStart;
    if (key == null || start == null) return false;
    final candidate = IntroRange(start, position);
    if (!candidate.valid) return false;
    try {
      await store.saveIntroRange(key, candidate.encode());
      range = candidate;
      pendingStart = null;
      return true;
    } catch (_) { return false; }
  }

  Future<void> clear() async {
    final key = scope;
    if (key != null) await store.saveIntroRange(key, null);
    range = null;
    pendingStart = null;
  }
}

/// Shared, remote-focusable controls for both playback backends.
class IntroActions extends StatelessWidget {
  const IntroActions({super.key, required this.controller,
    required this.position, required this.duration, required this.showSettings,
    required this.onChanged, required this.onSkip});
  final IntroMarkerController controller;
  final Duration position;
  final Duration duration;
  final bool showSettings;
  final VoidCallback onChanged;
  final ValueChanged<Duration> onSkip;

  @override
  Widget build(BuildContext context) {
    final es = Localizations.localeOf(context).languageCode == 'es';
    final range = controller.range;
    final skip = range?.canSkip(position, duration) ?? false;
    if (controller.scope == null || (!skip && !showSettings)) {
      return const SizedBox.shrink();
    }
    return Material(
      color: const Color(0xD91B2330),
      borderRadius: BorderRadius.circular(12),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (skip)
          TextButton.icon(
            onPressed: () => onSkip(range!.end),
            icon: const Icon(Icons.skip_next_rounded),
            label: Text(es ? 'Saltar intro' : 'Skip intro'),
          ),
        if (showSettings)
          PopupMenuButton<String>(
            tooltip: es ? 'Marcar introducción' : 'Mark intro',
            icon: const Icon(Icons.more_time, color: Colors.white),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'start',
                child: Text(es ? 'Marcar inicio aquí' : 'Mark start here')),
              if (controller.pendingStart != null)
                PopupMenuItem(value: 'end',
                  child: Text(es ? 'Marcar final aquí' : 'Mark end here')),
              if (range != null || controller.pendingStart != null)
                PopupMenuItem(value: 'clear',
                  child: Text(es ? 'Borrar marcas' : 'Clear markers')),
            ],
            onSelected: (action) async {
              var message = '';
              if (action == 'start') {
                controller.markStart(position);
                message = es ? 'Avanza al final de la intro y marca el final.' : 'Seek to the end of the intro and mark the end.';
              } else if (action == 'end') {
                final saved = await controller.markEnd(position);
                message = saved ? (es ? 'Introducción guardada' : 'Intro saved') :
                    (es ? 'Intervalo no válido o no guardado' : 'Invalid or unsaved interval');
              } else if (action == 'clear') {
                try { await controller.clear(); } catch (_) {
                  message = es ? 'No se pudieron borrar las marcas' : 'Could not clear markers';
                }
              }
              if (!context.mounted) return;
              onChanged();
              if (message.isNotEmpty) ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(message)));
            },
          ),
      ]),
    );
  }
}
