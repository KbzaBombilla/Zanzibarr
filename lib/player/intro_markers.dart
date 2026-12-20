import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../library/local_library.dart';
import '../theme/marea_theme.dart';
import '../theme/marea_tv.dart';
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

  /// Marker for this very episode. Cold opens differ per episode, so this
  /// (not the season) is the precise one.
  static String? episodeScopeFor(LocalLibraryItem? item) {
    if (item == null || !item.isEpisode) return null;
    if (item.tmdbId != null) {
      return 'tv:${item.tmdbId}:season:${item.season}:episode:${item.episode}';
    }
    return 'file:${ContainerPaths.current.stableKey(item.nzbPath)}';
  }

  /// Season-wide marker (the pre-2.5 behaviour). With smart intro on it is
  /// only a hint: it never shows the button by itself.
  /// Verified IDs share markers by season. When no ID exists, keep the marker
  /// local to the individual NZB rather than linking unrelated same-name shows.
  static String? scopeFor(LocalLibraryItem? item) {
    if (item == null || !item.isEpisode) return null;
    if (item.tmdbId != null) return 'tv:${item.tmdbId}:season:${item.season}';
    return 'file:${ContainerPaths.current.stableKey(item.nzbPath)}';
  }
}

/// Chapter titles that name the opening itself. Recaps, cold opens and
/// prologues are story, never intro.
bool isIntroChapterTitle(String title) {
  final t = title.toLowerCase().trim();
  if (t.isEmpty) return false;
  if (RegExp(r'\b(recap|previously|anteriormente|resumen|cold open|prologue|pr[oó]logo|preview|avance)\b')
      .hasMatch(t)) {
    return false;
  }
  return RegExp(r'^(?:\d+\s*[-.:]\s*)?(intro|introduction|introducci[oó]n|opening(?: credits| titles| theme)?|op|main titles?|title sequence|apertura|cabecera|cr[eé]ditos iniciales|t[ií]tulos? de cr[eé]dito)$')
      .hasMatch(t);
}

/// An intro chapter is plausible only between 15 s and 150 s long, starting
/// in the first 10 min and ending before the middle of the episode (the
/// limits Plex applies, plus an upper bound).
IntroRange? plausibleIntroChapter(Duration start, Duration end, Duration duration) {
  final length = end - start;
  if (start < Duration.zero || start > const Duration(minutes: 10)) return null;
  if (length < const Duration(seconds: 15) || length > const Duration(seconds: 150)) {
    return null;
  }
  if (duration > Duration.zero && end.inMilliseconds > duration.inMilliseconds / 2) {
    return null;
  }
  return IntroRange(start, end);
}

enum IntroConfidence { high, medium, low, none }

/// One intro decision with the evidence behind it. Only [IntroConfidence.high]
/// shows «Saltar intro»; nothing ever skips by itself.
class IntroDecision {
  const IntroDecision(this.range, this.confidence, this.methods);
  static const none = IntroDecision(null, IntroConfidence.none, []);
  static const algorithm = 'intro-v1';

  final IntroRange? range;
  final IntroConfidence confidence;
  final List<String> methods;

  bool get showButton => confidence == IntroConfidence.high && range != null;

  /// Two ranges agree when both edges are within 3 s.
  static bool agree(IntroRange a, IntroRange b) =>
      (a.start - b.start).abs() <= const Duration(seconds: 3) &&
      (a.end - b.end).abs() <= const Duration(seconds: 3);

  /// - Viewer's own mark on this episode → high (exact for this episode).
  /// - «Intro» chapter of the file that agrees with the season mark → high.
  /// - Chapter alone, or season mark alone → medium (kept, not shown).
  static IntroDecision decide({
    IntroRange? episode,
    IntroRange? season,
    IntroRange? chapter,
  }) {
    if (episode != null && episode.valid) {
      final also = [if (chapter != null && agree(episode, chapter)) 'chapter'];
      return IntroDecision(episode, IntroConfidence.high, ['manual-episode', ...also]);
    }
    if (chapter != null && season != null && agree(chapter, season)) {
      return IntroDecision(chapter, IntroConfidence.high, ['chapter', 'season-hint']);
    }
    if (chapter != null) {
      return IntroDecision(chapter, IntroConfidence.medium, ['chapter']);
    }
    if (season != null && season.valid) {
      return IntroDecision(season, IntroConfidence.medium, ['season-hint']);
    }
    return none;
  }

  String encode() => jsonEncode({
    'v': algorithm,
    'confidence': confidence.name,
    'methods': methods,
    if (range != null) 'start': range!.start.inMilliseconds,
    if (range != null) 'end': range!.end.inMilliseconds,
    'at': DateTime.now().millisecondsSinceEpoch,
  });
}

class IntroMarkerController {
  IntroMarkerController(this.store, {this.smart = true});
  final MediaPreferencesStore store;

  /// Smart intro (2.5). Off: the season mark is shown as before.
  bool smart;
  String? scope;
  String? episodeScope;
  IntroRange? episodeRange;
  IntroRange? seasonRange;
  IntroRange? chapterRange;
  Duration? pendingStart;
  IntroDecision decision = IntroDecision.none;
  String? _logged;

  /// The range «Saltar intro» uses, or null when it must stay hidden.
  IntroRange? get range {
    if (!smart) return episodeRange ?? seasonRange;
    return decision.showButton ? decision.range : null;
  }

  bool get hasMarks => episodeRange != null || seasonRange != null;

  Future<void> load(LocalLibraryItem? item) async {
    scope = IntroRange.scopeFor(item);
    episodeScope = IntroRange.episodeScopeFor(item);
    if (scope == episodeScope) scope = null;
    pendingStart = null;
    episodeRange = null;
    seasonRange = null;
    try {
      if (episodeScope != null) {
        episodeRange = IntroRange.decode(await store.loadIntroRange(episodeScope!));
      }
      if (scope != null) {
        seasonRange = IntroRange.decode(await store.loadIntroRange(scope!));
      }
    } catch (_) {}
    _evaluate();
  }

  /// Chapter evidence read from the file by the player (no extra download).
  void setChapter(IntroRange? chapter) {
    chapterRange = chapter;
    _evaluate();
  }

  void _evaluate() {
    decision = IntroDecision.decide(
        episode: episodeRange, season: seasonRange, chapter: chapterRange);
    final key = episodeScope;
    if (key == null || decision.confidence == IntroConfidence.none) return;
    final encoded = decision.encode();
    final signature = '${decision.confidence.name}${decision.methods}${decision.range?.encode()}';
    if (signature == _logged) return;
    _logged = signature;
    unawaited(store.saveIntroDetection(key, encoded).catchError((_) {}));
  }

  void markStart(Duration position) {
    pendingStart = position;
  }

  /// Saves the viewer's mark for this episode, and as a season hint.
  Future<bool> markEnd(Duration position) async {
    final start = pendingStart;
    final key = episodeScope ?? scope;
    if (key == null || start == null) return false;
    final candidate = IntroRange(start, position);
    if (!candidate.valid) return false;
    try {
      if (episodeScope != null) {
        await store.saveIntroRange(episodeScope!, candidate.encode());
        episodeRange = candidate;
      }
      if (scope != null) {
        await store.saveIntroRange(scope!, candidate.encode());
        seasonRange = candidate;
      }
      pendingStart = null;
      _evaluate();
      return true;
    } catch (_) { return false; }
  }

  Future<void> clear() async {
    if (episodeScope != null) await store.saveIntroRange(episodeScope!, null);
    if (scope != null) await store.saveIntroRange(scope!, null);
    episodeRange = null;
    seasonRange = null;
    pendingStart = null;
    _evaluate();
  }
}

String _clock(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// P4 «Marea Signature» skip control: coral→lagoon wave border, time left of
/// the intro inside the button, and «Deshacer» for 6 s after skipping. Also
/// keeps the marker menu (with controls visible) for both backends.
class IntroActions extends StatefulWidget {
  const IntroActions({super.key, required this.controller,
    required this.position, required this.duration, required this.showSettings,
    required this.onChanged, required this.onSkip});
  final IntroMarkerController controller;
  final Duration position;
  final Duration duration;
  final bool showSettings;
  final VoidCallback onChanged;
  final ValueChanged<Duration> onSkip;

  static const undoWindow = Duration(seconds: 6);

  @override
  State<IntroActions> createState() => _IntroActionsState();
}

class _IntroActionsState extends State<IntroActions> {
  Duration? _undoTo;
  Timer? _undoTimer;

  @override
  void dispose() {
    _undoTimer?.cancel();
    super.dispose();
  }

  void _skip(IntroRange range) {
    final from = widget.position;
    widget.onSkip(range.end);
    _undoTimer?.cancel();
    setState(() => _undoTo = from);
    _undoTimer = Timer(IntroActions.undoWindow, () {
      if (mounted) setState(() => _undoTo = null);
    });
  }

  void _undo() {
    final target = _undoTo;
    _undoTimer?.cancel();
    setState(() => _undoTo = null);
    if (target != null) widget.onSkip(target);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final es = Localizations.localeOf(context).languageCode == 'es';
    final range = controller.range;
    final skip = _undoTo == null &&
        (range?.canSkip(widget.position, widget.duration) ?? false);
    final settings = widget.showSettings &&
        (controller.episodeScope != null || controller.scope != null);
    if (!skip && _undoTo == null && !settings) return const SizedBox.shrink();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (settings) _markerMenu(es),
      if (settings && (skip || _undoTo != null)) const SizedBox(width: 8),
      if (_undoTo != null)
        _WavePill(
          key: const ValueKey('intro-undo'),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.check_rounded, size: 18, color: MareaColors.lagoon),
            const SizedBox(width: 8),
            Text(es ? 'Intro saltada' : 'Intro skipped',
                style: const TextStyle(color: MareaColors.foam, fontWeight: FontWeight.w600)),
            const SizedBox(width: 6),
            TextButton.icon(
              autofocus: MareaTv.enabled,
              onPressed: _undo,
              style: TextButton.styleFrom(foregroundColor: MareaColors.coral,
                  visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.undo_rounded, size: 18),
              label: Text(es ? 'Deshacer' : 'Undo'),
            ),
          ]),
        )
      else if (skip)
        _WavePill(
          key: const ValueKey('intro-skip'),
          onPressed: () => _skip(range),
          semantics: es ? 'Saltar intro' : 'Skip intro',
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 28, height: 28,
              decoration: BoxDecoration(color: MareaColors.coral.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(9)),
              child: const Icon(Icons.fast_forward_rounded, size: 18, color: MareaColors.coral)),
            const SizedBox(width: 10),
            Text(es ? 'Saltar intro' : 'Skip intro', style: const TextStyle(
                color: MareaColors.foam, fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(width: 10),
            Text(_clock(range!.end - widget.position), style: TextStyle(
                color: MareaColors.foam.withValues(alpha: 0.6), fontSize: 13,
                fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ),
    ]);
  }

  Widget _markerMenu(bool es) {
    final controller = widget.controller;
    return Material(
      color: const Color(0xD91B2330),
      borderRadius: BorderRadius.circular(12),
      child: PopupMenuButton<String>(
        tooltip: es ? 'Marcar introducción' : 'Mark intro',
        icon: const Icon(Icons.more_time, color: Colors.white),
        itemBuilder: (_) => [
          PopupMenuItem(value: 'start',
            child: Text(es ? 'Marcar inicio aquí' : 'Mark start here')),
          if (controller.pendingStart != null)
            PopupMenuItem(value: 'end',
              child: Text(es ? 'Marcar final aquí' : 'Mark end here')),
          if (controller.hasMarks || controller.pendingStart != null)
            PopupMenuItem(value: 'clear',
              child: Text(es ? 'Borrar marcas' : 'Clear markers')),
        ],
        onSelected: (action) async {
          var message = '';
          if (action == 'start') {
            controller.markStart(widget.position);
            message = es ? 'Avanza al final de la intro y marca el final.' : 'Seek to the end of the intro and mark the end.';
          } else if (action == 'end') {
            final saved = await controller.markEnd(widget.position);
            message = saved ? (es ? 'Introducción guardada para este capítulo' : 'Intro saved for this episode') :
                (es ? 'Intervalo no válido o no guardado' : 'Invalid or unsaved interval');
          } else if (action == 'clear') {
            try { await controller.clear(); } catch (_) {
              message = es ? 'No se pudieron borrar las marcas' : 'Could not clear markers';
            }
          }
          if (!mounted) return;
          widget.onChanged();
          if (message.isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(message)));
          }
        },
      ),
    );
  }
}

/// Dark pill with the Marea coral→lagoon border; focusable on the TV.
class _WavePill extends StatelessWidget {
  const _WavePill({super.key, required this.child, this.onPressed, this.semantics});
  final Widget child;
  final VoidCallback? onPressed;
  final String? semantics;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    final inner = Container(
      margin: const EdgeInsets.all(1.5),
      padding: EdgeInsets.fromLTRB(10, onPressed == null ? 2 : 8, 14, onPressed == null ? 2 : 8),
      decoration: BoxDecoration(color: const Color(0xF0121922),
          borderRadius: BorderRadius.circular(14.5)),
      child: child,
    );
    final pill = DecoratedBox(
      decoration: BoxDecoration(borderRadius: radius,
        gradient: const LinearGradient(colors: [MareaColors.coral, MareaColors.lagoon]),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6))]),
      child: inner,
    );
    if (onPressed == null) return pill;
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          // The remote lands on it; touch/desktop keep the player's keys.
          autofocus: MareaTv.enabled,
          borderRadius: radius,
          onTap: onPressed,
          focusColor: Colors.white24,
          child: pill,
        ),
      ),
    );
  }
}
