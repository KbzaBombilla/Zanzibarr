import 'package:flutter/material.dart';
import '../catalog/catalog_service.dart';
import '../catalog/catalog_widgets.dart';
import '../metadata/metadata_service.dart';
import '../settings/marea_features.dart';
import '../theme/marea_theme.dart';
import 'movie_progress.dart';
import 'saga_discovery.dart';
import 'saga_progress.dart';
import 'saga_widgets.dart';

class DiscoveryEntry {
  const DiscoveryEntry({required this.id, required this.title,
    required this.metadata, required this.open, this.year});
  final int id;
  final String title;
  final MediaMetadata? metadata;
  final int? year;
  final VoidCallback open;
  String get releaseDate => metadata?.releaseDate ?? '${year ?? 9999}-01-01';
  bool get movie => id > 0;
}

class SagaDiscoveryScreen extends StatefulWidget {
  const SagaDiscoveryScreen({super.key, required this.entries,
    this.initialTab = 0, required this.spanish, this.indexing = false});
  final List<DiscoveryEntry> entries;
  final int initialTab;
  final bool spanish, indexing;
  @override
  State<SagaDiscoveryScreen> createState() => _SagaDiscoveryScreenState();
}

class _SagaDiscoveryScreenState extends State<SagaDiscoveryScreen> {
  late final _entries = {for (final entry in widget.entries) entry.id: entry};
  late final Future<List<SagaDefinition>> _sagas = _loadSagas();
  late final Future<MonthlyTrendEstimate> _trends = _loadTrends();
  String _t(String es, String en) => widget.spanish ? es : en;
  Map<String, MovieProgressEntry> _progress = const {};
  bool _sagaProgress = false;

  @override
  void initState() {
    super.initState();
    MovieProgressStore.changes.addListener(_reloadProgress);
    MareaFeatures.shared.ensureLoaded().then((_) {
      if (!mounted) return;
      setState(() => _sagaProgress = MareaFeatures.shared.sagaProgress.value);
      _reloadProgress();
    });
  }

  @override
  void dispose() {
    MovieProgressStore.changes.removeListener(_reloadProgress);
    super.dispose();
  }

  Future<void> _reloadProgress() async {
    if (!_sagaProgress) return;
    final progress = await MovieProgressStore().load();
    if (mounted) setState(() => _progress = progress);
  }

  Future<MonthlyTrendEstimate> _loadTrends() async {
    final service = CatalogService();
    try {
      return await MonthlyTrendEstimate.load(() => service.trendingMovieIds(
        language: widget.spanish ? 'es-ES' : 'en-US'));
    } finally { service.dispose(); }
  }

  Future<List<SagaDefinition>> _loadSagas() async {
    List<SagaDefinition> definitions;
    try { definitions = await SagaDefinition.load(); }
    catch (_) { definitions = []; }
    final grouped = <String,List<DiscoveryEntry>>{};
    final names = <String,String>{};
    for (final entry in _entries.values) {
      final id = entry.metadata?.collectionId;
      final name = entry.metadata?.collectionName;
      if (!entry.movie || id == null || name == null) continue;
      final key = 'tmdb:$id';
      grouped.putIfAbsent(key, () => []).add(entry);
      names[key] = name;
    }
    final merged = <SagaDefinition>[];
    for (final saga in definitions) {
      final extra = grouped.remove(saga.id) ?? [];
      final added = extra.where((entry) => !saga.narrative.contains(entry.id)).toList()
        ..sort((a,b) => a.releaseDate.compareTo(b.releaseDate));
      final ids = [...saga.narrative, ...added.map((entry) => entry.id)];
      final release = [...saga.release, ...added.map((entry) => entry.id)];
      if (added.isNotEmpty) {
        release.sort((a,b) {
          final da = _entries[a]?.releaseDate ?? '9999';
          final db = _entries[b]?.releaseDate ?? '9999';
          final order = da.compareTo(db);
          return order != 0 ? order : a.compareTo(b);
        });
      }
      merged.add(SagaDefinition(saga.id, names[saga.id] ?? saga.name,
        saga.mode, ids, release));
    }
    for (final row in grouped.entries) {
      row.value.sort((a,b) => a.releaseDate.compareTo(b.releaseDate));
      final ids = row.value.map((entry) => entry.id).toList();
      merged.add(SagaDefinition(row.key,names[row.key]!, 'estreno', ids, ids));
    }
    final available = _entries.keys.toSet();
    return normalizeMovieSagas(merged, available);
  }

  Widget _poster(DiscoveryEntry entry, {double width = 48}) => SizedBox(
    width: width, height: width * 1.5,
    child: ClipRRect(borderRadius: BorderRadius.circular(7),
      child: CatalogPoster(path: entry.metadata?.posterUrl(width: 185),
        title: entry.title, year: entry.year,
        icon: entry.movie ? Icons.movie_outlined : Icons.tv_rounded)));

  Widget _item(DiscoveryEntry entry, int number, {bool rating = false}) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    leading: Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width: 28, child: Text('$number', textAlign: TextAlign.center)),
      const SizedBox(width: 6), _poster(entry),
    ]),
    title: Text(entry.title),
    subtitle: Text([
      if (entry.year != null) '${entry.year}',
      if (!entry.movie) _t('Serie', 'Series'),
      if (rating && entry.metadata?.tmdbRating != null)
        '★ ${entry.metadata!.tmdbRating!.toStringAsFixed(1)} TMDB',
    ].join(' · ')),
    trailing: const Icon(Icons.chevron_right),
    onTap: entry.open,
  );

  void _openSaga(SagaDefinition saga) {
    if (_sagaProgress) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
          SagaDetailPage(saga: saga, entries: _entries, spanish: widget.spanish)));
      return;
    }
    var releaseOrder = false;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) =>
      StatefulBuilder(builder: (ctx,setPageState) {
        final ids = saga.available(_entries.keys.toSet(), releaseOrder: releaseOrder);
        return Scaffold(appBar: AppBar(title: Text(saga.name)),
          body: ListView(children: [
            Padding(padding: const EdgeInsets.all(16), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_t('${ids.length} títulos disponibles · ${saga.narrative.length} registrados',
                  '${ids.length} available · ${saga.narrative.length} listed')),
                if (saga.mode != 'estreno') ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, children: [
                    ChoiceChip(label: Text(_t('Orden recomendado', 'Recommended')),
                      selected: !releaseOrder, onSelected: (_) => setPageState(() => releaseOrder = false)),
                    ChoiceChip(label: Text(_t('Por estreno', 'Release order')),
                      selected: releaseOrder, onSelected: (_) => setPageState(() => releaseOrder = true)),
                  ]),
                  Text(_t('Orden orientativo de las películas.',
                    'Suggested movie order.')),
                ],
              ])),
            for (var i = 0; i < ids.length; i++) _item(_entries[ids[i]]!, i+1),
          ]));
      })));
  }

  // A known poster is a better card preview than a generic placeholder.
  // Preserve the actual narrative/release order inside the saga.
  Iterable<int> _previewIds(List<int> ids) => [
    ...ids.where((id) => _entries[id]?.metadata?.posterUrl() != null),
    ...ids.where((id) => _entries[id]?.metadata?.posterUrl() == null),
  ].take(2);

  Widget _sagaList() => FutureBuilder<List<SagaDefinition>>(
    future: _sagas, builder: (context,snapshot) {
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final sagas = snapshot.data!;
      if (sagas.isEmpty) {
        return Center(child: Padding(padding: const EdgeInsets.all(24),
          child: Text(_t('No hay sagas con dos títulos identificados en el catálogo.',
            'No sagas with two identified titles in your library.'))));
      }
      return ListView.builder(itemCount: sagas.length, itemBuilder: (_,i) {
        final saga = sagas[i];
        final ids = saga.available(_entries.keys.toSet());
        if (_sagaProgress) return _sagaCard(saga, ids);
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: SizedBox(width: 93, child: Row(children: [
            for (final id in _previewIds(ids)) _poster(_entries[id]!,width: 44),
          ])),
          title: Text(saga.name),
          subtitle: Text(_t('${ids.length} disponibles', '${ids.length} available')),
          trailing: const Icon(Icons.chevron_right), onTap: () => _openSaga(saga));
      });
    });

  /// S0 card + S4 tide gauge + S2 stage line.
  Widget _sagaCard(SagaDefinition saga, List<int> ids) {
    final progress = SagaProgress.compute(saga.narrative, _entries.keys.toSet(), _progress);
    final muted = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openSaga(saga),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            TideGauge(available: progress.availableFraction,
                saga: progress.sagaFraction, size: 52),
            const SizedBox(width: 12),
            for (final id in _previewIds(ids)) Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _poster(_entries[id]!, width: 36)),
            const SizedBox(width: 8),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(saga.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
              const SizedBox(height: 2),
              Text(_t('${progress.watchedAvailable} de ${progress.available} disponibles vistas · ${progress.total} en la saga',
                  '${progress.watchedAvailable} of ${progress.available} available watched · ${progress.total} in saga'),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: muted, fontSize: 12.5)),
              const SizedBox(height: 8),
              SagaStageBar(films: progress.films, height: 5, gap: 3),
            ])),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, color: progress.stage == SagaStage.inProgress
                ? MareaColors.coral : muted),
          ]),
        ),
      ),
    );
  }

  Widget _rankList(List<DiscoveryEntry> entries, String note, {bool rating = false}) =>
    ListView(children: [
      Padding(padding: const EdgeInsets.all(16), child: Text(note)),
      if (widget.indexing) Padding(padding: const EdgeInsets.symmetric(horizontal:16),
        child: Text(_t('El catálogo aún está identificando títulos; vuelve a abrir esta sección después.',
          'The library is still identifying titles; reopen this page later.'))),
      if (entries.isEmpty) Padding(padding: const EdgeInsets.all(24),child: Text(
        _t('No hay coincidencias disponibles por ahora.', 'No available matches yet.'))),
      for (var i = 0; i < entries.length; i++) _item(entries[i],i+1,rating: rating),
    ]);

  Widget _trendList() => FutureBuilder<MonthlyTrendEstimate>(
    future: _trends, builder: (_,snapshot) {
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final data = snapshot.data!;
      return _rankList([for (final id in data.ids) if (_entries.containsKey(id)) _entries[id]!],
        _t('Estimación del mes: ${data.days} días de tendencias semanales TMDB. No son reproducciones reales.',
          'Monthly estimate: ${data.days} days of TMDB weekly charts. Not actual views.'));
    });

  Widget _topList() {
    final entries = _entries.values.where((entry) =>
      entry.movie && (entry.metadata?.tmdbVotes ?? 0) >= 500 &&
      entry.metadata?.tmdbRating != null).toList()
      ..sort((a,b) {
        final rank = b.metadata!.tmdbRating!.compareTo(a.metadata!.tmdbRating!);
        return rank != 0 ? rank : b.metadata!.tmdbVotes!.compareTo(a.metadata!.tmdbVotes!);
      });
    return _rankList(entries, _t('Mejor valoradas en TMDB de tu catálogo · mínimo 500 votos.',
      'Highest rated in your library · at least 500 TMDB votes.'),rating:true);
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3, initialIndex: widget.initialTab, child: Scaffold(
      appBar: AppBar(title: Text(_t('Sagas y rankings','Sagas and rankings')),
        bottom: TabBar(tabs: [
          Tab(text: _t('Sagas','Sagas')),
          Tab(text: _t('Este mes','This month')),
          Tab(text: _t('Mejor valoradas','Top rated')),
        ])),
      body: TabBarView(children: [_sagaList(), _trendList(), _topList()]),
    ));
}
