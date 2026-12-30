import 'dart:async';

import 'package:flutter/material.dart';

import '../player/player_launcher.dart';
import '../theme/marea_theme.dart';
import '../theme/marea_tv.dart';
import 'addon_catalog_client.dart';

class AddonTitleDetails extends StatefulWidget {
  const AddonTitleDetails({
    super.key, required this.client, required this.uri,
    required this.manifest, required this.title, this.headerBuilder,
  });

  final AddonCatalogClient client;
  final Uri uri;
  final AddonManifest manifest;
  final AddonTitle title;
  final Widget Function(Widget actions)? headerBuilder;

  @override
  State<AddonTitleDetails> createState() => _AddonTitleDetailsState();
}

class _AddonTitleDetailsState extends State<AddonTitleDetails> {
  late final Future<List<AddonEpisode>> _episodes = widget.client.episodes(
      widget.uri, widget.manifest, widget.title);
  bool _busy = false;
  String? _error;

  Future<void> _select(String id, String label) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final streams = await widget.client.streams(widget.uri, widget.manifest,
          widget.title.type, id);
      if (!mounted) return;
      if (streams.isEmpty) {
        setState(() => _error = 'El addon no devolvió enlaces HTTPS compatibles.');
        return;
      }
      final choice = await showAddonQualityPicker(context, streams);
      if (!mounted || choice == null) return;
      await playAddonStream(context, choice, label);
    } on AddonCatalogException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title;
    final actions = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_busy) const LinearProgressIndicator(),
      if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      if (title.type == 'movie')
        FilledButton.icon(autofocus: MareaTv.enabled, onPressed: _busy ? null :
            () => unawaited(_select(title.id, title.name)),
          icon: const Icon(Icons.play_arrow), label: const Text('Reproducir')),
    ]);
    final header = widget.headerBuilder?.call(actions);
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: header != null,
      appBar: AppBar(backgroundColor: header != null ? Colors.transparent : null,
          title: header == null ? Text(title.name) : null),
      body: ListView(padding: header == null ? const EdgeInsets.all(20) :
          const EdgeInsets.only(bottom: 24), children: [
        if (header != null) header else ...[
          if (title.poster != null)
            Center(child: ClipRRect(borderRadius: BorderRadius.circular(12),
              child: Image.network(title.poster.toString(), height: 220,
                  errorBuilder: (_, _, _) => const Icon(Icons.movie, size: 96)))),
          const SizedBox(height: 16),
          Text(title.name, style: Theme.of(context).textTheme.headlineSmall),
          if (title.releaseInfo != null) Text(title.releaseInfo!),
          if (title.description != null) ...[
            const SizedBox(height: 12), Text(title.description!),
          ],
          const SizedBox(height: 16), actions,
        ],
        if (title.type == 'series')
          Padding(padding: const EdgeInsets.all(20), child:
          FutureBuilder<List<AddonEpisode>>(future: _episodes, builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return const Text('No se pudieron consultar los episodios del addon.');
            }
            final episodes = snapshot.data ?? const <AddonEpisode>[];
            if (episodes.isEmpty) {
              return const Text('El addon no proporciona una lista de episodios compatible.');
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final season in episodes.map((e) => e.season).toSet())
                ExpansionTile(
                  title: Text('Temporada $season'),
                  initiallyExpanded: season == episodes.first.season,
                  children: [
                    for (final episode in episodes.where((e) => e.season == season))
                      ListTile(title: Text('${episode.episode}. ${episode.title}'),
                          trailing: const Icon(Icons.play_arrow),
                          enabled: !_busy,
                          onTap: () => unawaited(_select(episode.id,
                              '${title.name} · T$season E${episode.episode}'))),
                  ],
                ),
            ]);
          }),
          ),
      ]),
    );
  }
}


Future<void> playAddonStream(BuildContext context, AddonStream stream, String label) async {
  await Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => _AddonVideo(uri: stream.uri, label: label),
  ));
}

/// Same quality-first interaction used in the main movie details. Resolution
/// is taken only from the provider's announced label, not guessed from a URL.
Future<AddonStream?> showAddonQualityPicker(BuildContext context,
    List<AddonStream> streams) {
  if (streams.isEmpty) return Future.value();
  return showModalBottomSheet<AddonStream>(
    context: context, showDragHandle: true, isScrollControlled: true,
    builder: (_) => _AddonQualitySheet(streams: streams),
  );
}

class _AddonQualitySheet extends StatefulWidget {
  const _AddonQualitySheet({required this.streams});
  final List<AddonStream> streams;

  @override
  State<_AddonQualitySheet> createState() => _AddonQualitySheetState();
}

class _AddonQualitySheetState extends State<_AddonQualitySheet> {
  late var selected = widget.streams.first;
  late final resolutions = widget.streams.map((s) => s.quality).toSet().toList();

  String qualityLabel(int quality) => quality == 2160 ? '4K' :
      quality == 0 ? 'Otra' : '${quality}p';

  @override
  Widget build(BuildContext context) => SafeArea(
    child: FractionallySizedBox(heightFactor: .75, child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Elegir calidad', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final quality in resolutions)
            ChoiceChip(autofocus: MareaTv.enabled && quality == resolutions.first,
                label: Text(qualityLabel(quality)),
                selected: selected.quality == quality,
                selectedColor: MareaColors.coral.withValues(alpha: .25),
                onSelected: (_) => setState(() =>
                    selected = widget.streams.firstWhere((s) => s.quality == quality))),
        ]),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: () => Navigator.pop(context, selected),
            icon: const Icon(Icons.play_arrow), label: const Text('Reproducir')),
        const SizedBox(height: 8),
        Text('Otras versiones de esta calidad',
            style: Theme.of(context).textTheme.bodySmall),
        Expanded(child: ListView(
          children: [
            for (final stream in widget.streams.where((s) => s.quality == selected.quality))
              ListTile(leading: Icon(stream == selected ? Icons.check_circle : Icons.play_circle_outline),
                title: Text(stream.label),
                onTap: () => setState(() => selected = stream)),
          ],
        )),
      ]),
    )),
  );
}

class _AddonVideo extends StatefulWidget {
  const _AddonVideo({required this.uri, required this.label});
  final Uri uri;
  final String label;

  @override
  State<_AddonVideo> createState() => _AddonVideoState();
}

class _AddonVideoState extends State<_AddonVideo> {
  bool _failed = false;
  late final Widget? _video = PlayerLauncher.createDirectVideo(widget.uri,
      title: widget.label, onError: () { if (mounted) setState(() => _failed = true); });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: MareaTv.enabled ? null : AppBar(title: Text(widget.label)),
    backgroundColor: Colors.black,
    body: Center(child: _failed || _video == null
        ? Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('No se pudo reproducir este enlace.', style: TextStyle(color: Colors.white)),
          TextButton(autofocus: true, onPressed: () => Navigator.maybePop(context), child: const Text('Volver')),
        ])
        : _video),
  );
}
