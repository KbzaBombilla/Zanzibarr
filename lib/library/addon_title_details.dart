import 'dart:async';

import 'package:flutter/material.dart';

import '../player/player_launcher.dart';
import 'addon_catalog_client.dart';

class AddonTitleDetails extends StatefulWidget {
  const AddonTitleDetails({
    super.key, required this.client, required this.uri,
    required this.manifest, required this.title,
  });

  final AddonCatalogClient client;
  final Uri uri;
  final AddonManifest manifest;
  final AddonTitle title;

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
      final choice = await showModalBottomSheet<AddonStream>(
        context: context, showDragHandle: true, isScrollControlled: true,
        builder: (context) => SafeArea(
          child: FractionallySizedBox(heightFactor: .75,
            child: Column(children: [
              const Padding(padding: EdgeInsets.all(12),
                child: Text('Selecciona enlace · Addon')),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 20),
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context, streams.first),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Reproducir mejor resolución anunciada'))),
              Expanded(child: ListView.builder(
                itemCount: streams.length,
                itemBuilder: (context, index) => ListTile(
                  leading: const Icon(Icons.play_circle_outline),
                  title: Text(streams[index].label),
                  subtitle: streams[index].quality > 0
                      ? Text('${streams[index].quality}p') : null,
                  onTap: () => Navigator.pop(context, streams[index]),
                ),
              )),
            ]),
          ),
        ),
      );
      if (!mounted || choice == null) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _AddonVideo(uri: choice.uri, label: label),
      ));
    } on AddonCatalogException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title;
    return Scaffold(
      appBar: AppBar(title: Text(title.name)),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (title.poster != null)
          Center(child: ClipRRect(borderRadius: BorderRadius.circular(12),
            child: Image.network(title.poster.toString(), height: 220,
                errorBuilder: (_, _, _) => const Icon(Icons.movie, size: 96)))),
        const SizedBox(height: 16),
        Text(title.name, style: Theme.of(context).textTheme.headlineSmall),
        Text([if (title.releaseInfo != null) title.releaseInfo!, widget.manifest.name,
          'Addon'].join(' · ')),
        if (title.description != null) ...[
          const SizedBox(height: 12), Text(title.description!),
        ],
        const SizedBox(height: 16),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        if (title.type == 'movie')
          FilledButton.icon(onPressed: _busy ? null :
              () => unawaited(_select(title.id, title.name)),
            icon: const Icon(Icons.play_arrow), label: const Text('Ver enlaces del addon'))
        else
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
      ]),
    );
  }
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
  late final Widget? _video = PlayerLauncher.createLocalVideo(widget.uri,
      onError: () { if (mounted) setState(() => _failed = true); });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.label)),
    backgroundColor: Colors.black,
    body: Center(child: _failed || _video == null
        ? const Text('No se pudo reproducir este enlace.', style: TextStyle(color: Colors.white))
        : _video),
  );
}
