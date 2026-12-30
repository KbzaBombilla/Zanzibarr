import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../catalog/catalog_service.dart';
import '../catalog/catalog_widgets.dart';
import '../metadata/metadata_service.dart';
import '../theme/marea_theme.dart';
import 'movie_progress.dart';
import 'saga_discovery.dart';
import 'saga_discovery_screen.dart';
import 'saga_progress.dart';
import 'saga_metadata.dart';

/// S4 «indicador de marea»: the water level is the share of the available
/// films seen; the thin outer ring is the share of the whole saga.
class TideGauge extends StatefulWidget {
  const TideGauge({super.key, required this.available, required this.saga,
      this.size = 56, this.label});
  final double available, saga, size;
  final String? label;

  @override
  State<TideGauge> createState() => _TideGaugeState();
}

class _TideGaugeState extends State<TideGauge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
      vsync: this, duration: const Duration(seconds: 5));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduced motion (and widget tests) get a still sea.
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still || widget.size < 64) {
      _wave.stop();
    } else if (!_wave.isAnimating) {
      _wave.repeat();
    }
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final percent = (widget.available * 100).round();
    final size = widget.size;
    return Semantics(
      label: '$percent %${widget.label == null ? '' : ' ${widget.label}'}',
      child: SizedBox.square(
        dimension: size,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _wave,
            builder: (_, _) => CustomPaint(
              painter: _TidePainter(widget.available.clamp(0, 1),
                  widget.saga.clamp(0, 1), _wave.value),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('$percent%', style: TextStyle(color: MareaColors.foam,
                      fontWeight: FontWeight.w800, fontSize: size * 0.23,
                      height: 1, fontFeatures: const [FontFeature.tabularFigures()],
                      shadows: const [Shadow(color: Colors.black54, blurRadius: 6)])),
                  if (widget.label != null && size >= 90)
                    Text(widget.label!, style: TextStyle(
                        color: MareaColors.foam.withValues(alpha: 0.85),
                        fontSize: size * 0.075)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TidePainter extends CustomPainter {
  _TidePainter(this.level, this.ring, this.phase);
  final double level, ring, phase;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final center = Offset(r, r);
    final circle = Path()..addOval(Rect.fromCircle(center: center, radius: r));
    canvas.drawPath(circle, Paint()..color = const Color(0xFF0D1620));
    canvas.save();
    canvas.clipPath(circle);
    if (level > 0) {
      final y = size.height * (1 - level);
      final amp = size.height * 0.035;
      final wave = Path()..moveTo(0, size.height)..lineTo(0, y);
      for (var x = 0.0; x <= size.width; x += 2) {
        wave.lineTo(x, y + math.sin((x / size.width + phase) * 2 * math.pi) * amp);
      }
      wave..lineTo(size.width, size.height)..close();
      canvas.drawPath(wave, Paint()..shader = const LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [MareaColors.coral, MareaColors.lagoonDeep],
      ).createShader(Offset.zero & size)..color = Colors.white.withValues(alpha: 0.92));
    }
    canvas.restore();
    final stroke = math.max(1.5, size.width * 0.02);
    final inner = r - stroke * 2.2;
    canvas.drawCircle(center, r - stroke / 2, Paint()
      ..style = PaintingStyle.stroke..strokeWidth = stroke
      ..color = MareaColors.lagoon.withValues(alpha: 0.25));
    canvas.drawCircle(center, inner, Paint()
      ..style = PaintingStyle.stroke..strokeWidth = stroke
      ..color = MareaColors.foam.withValues(alpha: 0.12));
    if (ring > 0) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: inner),
          -math.pi / 2, 2 * math.pi * ring, false, Paint()
            ..style = PaintingStyle.stroke..strokeWidth = stroke
            ..strokeCap = StrokeCap.round..color = MareaColors.foam);
    }
  }

  @override
  bool shouldRepaint(_TidePainter old) =>
      old.level != level || old.ring != ring || old.phase != phase;
}

/// S2 «línea de etapas»: one segment per film, in the chosen order.
class SagaStageBar extends StatelessWidget {
  const SagaStageBar({super.key, required this.films, this.height = 6, this.gap = 4});
  final List<SagaFilm> films;
  final double height, gap;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(children: [
      for (var i = 0; i < films.length; i++) ...[
        if (i > 0) SizedBox(width: gap),
        Expanded(child: SizedBox(height: height,
            child: CustomPaint(painter: _StagePainter(films[i])))),
      ],
    ]),
  );
}

class _StagePainter extends CustomPainter {
  _StagePainter(this.film);
  final SagaFilm film;
  static const _track = Color(0xFF26313D);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(Offset.zero & size,
        Radius.circular(size.height / 2));
    canvas.save();
    canvas.clipRRect(rect);
    switch (film.state) {
      case SagaFilmState.watched:
        canvas.drawRect(Offset.zero & size, Paint()..color = MareaColors.lagoon);
      case SagaFilmState.started:
        canvas.drawRect(Offset.zero & size, Paint()..color = _track);
        canvas.drawRect(Offset.zero & Size(size.width * film.progress, size.height),
            Paint()..color = MareaColors.coral);
      case SagaFilmState.pending:
        canvas.drawRect(Offset.zero & size, Paint()..color = _track);
      case SagaFilmState.unavailable:
        // Dashed: part of the saga, not in the library.
        final dash = Paint()..color = _track;
        for (var x = 0.0; x < size.width; x += 7) {
          canvas.drawRect(Rect.fromLTWH(x, 0, 4, size.height), dash);
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.film.state != film.state || old.film.progress != film.progress;
}

String sagaDuration(int minutes, bool spanish) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Saga page: S0 structure (header, order chips, numbered list) with the
/// tide gauge and the stage line.
class SagaDetailPage extends StatefulWidget {
  const SagaDetailPage({super.key, required this.saga, required this.entries,
      required this.spanish, this.store, this.missingTitles});
  final SagaDefinition saga;
  final Map<int, DiscoveryEntry> entries;
  final bool spanish;

  /// Tests and previews only: in-memory progress and offline missing titles.
  final MovieProgressStore? store;
  final Map<int, CatalogTitle>? missingTitles;

  @override
  State<SagaDetailPage> createState() => _SagaDetailPageState();
}

class _SagaDetailPageState extends State<SagaDetailPage> {
  final _missing = <int, MediaMetadata>{};
  bool _loadingMetadata = false;
  Map<String, MovieProgressEntry> _progress = const {};
  bool _releaseOrder = false;
  String _t(String es, String en) => widget.spanish ? es : en;

  @override
  void initState() {
    super.initState();
    MovieProgressStore.changes.addListener(_reload);
    _reload();
    _loadMissing();
  }

  @override
  void dispose() {
    MovieProgressStore.changes.removeListener(_reload);
    super.dispose();
  }

  MovieProgressStore get _store => widget.store ?? MovieProgressStore();

  Future<void> _reload() async {
    final progress = await _store.load();
    if (mounted) setState(() => _progress = progress);
  }

  // A library entry may also be missing its poster. Do not fetch complete
  // entries or change their availability. Retry only unresolved records.
  List<int> get _metadataIds => {
    ...widget.saga.narrative,
    ...widget.saga.release,
  }.where((id) => id > 0 &&
      widget.entries[id]?.metadata?.posterUrl() == null &&
      _missing[id]?.posterUrl() == null).toList();

  Future<void> _loadMissing() async {
    if (widget.missingTitles != null) {
      _missing.addAll({
        for (final item in widget.missingTitles!.entries)
          item.key: SagaMetadataLoader.fromSummary(item.value),
      });
      return;
    }
    final ids = _metadataIds;
    if (_loadingMetadata || ids.isEmpty) return;
    setState(() => _loadingMetadata = true);
    final language = widget.spanish ? 'es-ES' : 'en-US';
    final collection = widget.saga.id.startsWith('tmdb:')
        ? int.tryParse(widget.saga.id.substring(5))
        : null;
    try {
      await SagaMetadataLoader().load(
        ids: ids,
        language: language,
        collectionId: collection,
        isActive: () => mounted,
        onTitle: (id, data) {
          if (mounted) setState(() => _missing[id] = data);
        },
      );
    } catch (_) {
      // Keep every result already available; the retry action remains visible.
    } finally {
      if (mounted) setState(() => _loadingMetadata = false);
    }
  }

  Future<void> _setWatched(int id, bool watched) async {
    await _store.setWatched('tmdb:$id', watched);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(watched
        ? _t('Marcada como vista', 'Marked as watched')
        : _t('Marcada como pendiente', 'Marked as unwatched'))));
  }

  String? _knownTitle(int id) => widget.entries[id]?.title ?? _missing[id]?.title;

  String _titleOf(int id) => _knownTitle(id) ?? (_loadingMetadata
      ? _t('Cargando título…', 'Loading title…')
      : _t('Ficha no disponible', 'Title unavailable'));

  int? _yearOf(int id) => widget.entries[id]?.year ?? _missing[id]?.year;

  Widget _poster(int id, double width) {
    final entry = widget.entries[id];
    final missing = _missing[id];
    return SizedBox(width: width, height: width * 1.5,
      child: ClipRRect(borderRadius: BorderRadius.circular(7),
        child: CatalogPoster(
          path: entry?.metadata?.posterUrl(width: 185) ?? missing?.posterUrl(width: 185),
          title: _knownTitle(id), year: _yearOf(id), icon: Icons.movie_outlined)));
  }

  @override
  Widget build(BuildContext context) {
    final saga = widget.saga;
    final order = _releaseOrder ? saga.release : saga.narrative;
    final progress = SagaProgress.compute(order, widget.entries.keys.toSet(), _progress);
    final next = progress.next;
    final remaining = progress.remainingMinutes(
        (id) => widget.entries[id]?.metadata?.runtimeMinutes);
    final stage = progress.stage;
    final done = stage == SagaStage.availableDone || stage == SagaStage.complete;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.62);
    String pct(double v) => '${(v * 100).round()} %';

    return Scaffold(
      appBar: AppBar(title: Text(saga.name)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          TideGauge(available: progress.availableFraction, saga: progress.sagaFraction,
              size: 112, label: _t('disponible', 'available')),
          const SizedBox(width: 18),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_t('${progress.total} películas · ${progress.available} disponibles',
                '${progress.total} films · ${progress.available} available'),
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(_t('Saga completa: ${progress.watched}/${progress.total} · ${pct(progress.sagaFraction)}',
                'Whole saga: ${progress.watched}/${progress.total} · ${pct(progress.sagaFraction)}'),
                style: TextStyle(color: muted, fontSize: 13)),
            Text(_t('Disponibles: ${progress.watchedAvailable}/${progress.available} · ${pct(progress.availableFraction)}',
                'Available: ${progress.watchedAvailable}/${progress.available} · ${pct(progress.availableFraction)}'),
                style: TextStyle(color: muted, fontSize: 13)),
            if (!done && remaining != null && remaining > 0)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(
                  _t('Te quedan ${sagaDuration(remaining, true)} de lo disponible',
                      '${sagaDuration(remaining, false)} left of what is available'),
                  style: TextStyle(color: muted, fontSize: 12))),
          ])),
        ]),
        const SizedBox(height: 16),
        SagaStageBar(films: progress.films),
        const SizedBox(height: 16),
        if (done)
          Row(children: [
            const Icon(Icons.check_circle_rounded, color: MareaColors.lagoon, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(stage == SagaStage.complete
                ? _t('Has visto la saga completa', 'You have seen the whole saga')
                : _t('Has visto todo lo disponible', 'You have seen everything available'))),
          ])
        else if (next != null && widget.entries[next.id] != null)
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50),
                backgroundColor: MareaColors.coral, foregroundColor: MareaColors.onCoral),
            onPressed: widget.entries[next.id]!.open,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(
              '${stage == SagaStage.notStarted ? _t('Empezar', 'Start') : _t('Continuar', 'Continue')} · ${_titleOf(next.id)}',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        if (saga.mode != 'estreno') ...[
          const SizedBox(height: 14),
          Wrap(spacing: 8, children: [
            ChoiceChip(label: Text(_t('Orden recomendado', 'Recommended')),
                selected: !_releaseOrder, onSelected: (_) => setState(() => _releaseOrder = false)),
            ChoiceChip(label: Text(_t('Por estreno', 'Release order')),
                selected: _releaseOrder, onSelected: (_) => setState(() => _releaseOrder = true)),
          ]),
          Text(saga.viewingNote(widget.spanish), style: TextStyle(color: muted)),
        ],
        if (_loadingMetadata)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(minHeight: 2),
          )
        else if (widget.missingTitles == null && _metadataIds.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _loadMissing,
              icon: const Icon(Icons.refresh),
              label: Text(_t('Reintentar carátulas', 'Retry artwork')),
            ),
          ),
        const SizedBox(height: 10),
        for (var i = 0; i < progress.films.length; i++)
          _filmRow(progress.films[i], i + 1, muted),
      ]),
    );
  }

  Widget _filmRow(SagaFilm film, int number, Color muted) {
    final entry = widget.entries[film.id];
    final year = _yearOf(film.id);
    final runtime = entry?.metadata?.runtimeMinutes;
    final subtitle = <String>[
      if (year != null) '$year',
      if (runtime != null && runtime > 0) sagaDuration(runtime, widget.spanish),
      if (film.state == SagaFilmState.watched) _t('Vista', 'Watched'),
      if (!film.available) _t('No disponible', 'Not available'),
    ].join(' · ');
    return Opacity(
      opacity: film.available ? 1 : 0.62,
      child: Card(
        margin: const EdgeInsets.only(bottom: 8),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          // Unavailable films are informative only: no tap, no download.
          onTap: entry?.open,
          leading: Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 24, child: Text('$number', textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700))),
            const SizedBox(width: 6),
            _poster(film.id, 40),
          ]),
          title: Text(_titleOf(film.id), maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: film.state == SagaFilmState.started
              ? Padding(padding: const EdgeInsets.only(top: 6), child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(value: film.progress, minHeight: 4,
                      color: MareaColors.coral, backgroundColor: Colors.white12)))
              : Text(subtitle, style: TextStyle(color: muted, fontSize: 12.5)),
          trailing: !film.available && film.state != SagaFilmState.watched
              ? null
              : PopupMenuButton<bool>(
                  tooltip: _t('Opciones', 'Options'),
                  icon: film.state == SagaFilmState.watched
                      ? const Icon(Icons.check_circle_rounded, color: MareaColors.lagoon)
                      : const Icon(Icons.more_vert_rounded),
                  onSelected: (watched) => _setWatched(film.id, watched),
                  itemBuilder: (_) => [
                    if (film.state != SagaFilmState.watched)
                      PopupMenuItem(value: true, child: Text(_t('Marcar como vista', 'Mark as watched'))),
                    if (film.state == SagaFilmState.watched)
                      PopupMenuItem(value: false, child: Text(_t('Marcar como pendiente', 'Mark as unwatched'))),
                  ],
                ),
        ),
      ),
    );
  }
}
