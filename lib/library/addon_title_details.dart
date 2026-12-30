import 'dart:async';

import 'package:flutter/material.dart';

import '../player/player_launcher.dart';
import '../theme/marea_tv.dart';
import 'addon_catalog_client.dart';
import 'quality_pills.dart';
import 'version_picker.dart' show formatVersionSize;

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
  String? _selectedEpisode;

  Widget _playable(String id, String label) => _AddonPlayableOptions(
    key: ValueKey('addon-playable:$id'),
    client: widget.client, uri: widget.uri, manifest: widget.manifest,
    mediaType: widget.title.type, videoId: id, title: label,
  );

  @override
  Widget build(BuildContext context) {
    final title = widget.title;
    final actions = title.type == 'movie'
        ? _playable(title.id, title.name) : const SizedBox.shrink();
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
                    for (final episode in episodes.where((e) => e.season == season)) ...[
                      ListTile(title: Text('${episode.episode}. ${episode.title}'),
                          trailing: Icon(_selectedEpisode == episode.id
                              ? Icons.expand_less : Icons.expand_more),
                          onTap: () => setState(() => _selectedEpisode =
                              _selectedEpisode == episode.id ? null : episode.id)),
                      // Resolve exactly one explicitly selected episode. Never
                      // enumerate the streams for all episodes on opening a series.
                      if (_selectedEpisode == episode.id)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          child: _playable(episode.id,
                              '${title.name} · T$season E${episode.episode}'),
                        ),
                    ],
                  ],
                ),
            ]);
          }),
          ),
      ]),
    );
  }
}

/// One title/episode's announced streams. The provider lookup is in memory,
/// never a media fetch; only an explicit Reproducir click opens a video.
class _AddonPlayableOptions extends StatefulWidget {
  const _AddonPlayableOptions({
    super.key, required this.client, required this.uri, required this.manifest,
    required this.mediaType, required this.videoId, required this.title,
  });

  final AddonCatalogClient client;
  final Uri uri;
  final AddonManifest manifest;
  final String mediaType;
  final String videoId;
  final String title;

  @override
  State<_AddonPlayableOptions> createState() => _AddonPlayableOptionsState();
}

class _AddonPlayableOptionsState extends State<_AddonPlayableOptions> {
  List<AddonStream> _streams = const [];
  AddonStream? _selected;
  String? _error;
  bool _loading = true;
  bool _acting = false;
  int _generation = 0;
  final _playFocus = FocusNode(debugLabel: 'Addon selected play');

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant _AddonPlayableOptions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.videoId != oldWidget.videoId ||
        widget.uri != oldWidget.uri || widget.client != oldWidget.client) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final previous = _selected;
    setState(() { _loading = true; _error = null; });
    try {
      final streams = await widget.client.streams(widget.uri, widget.manifest,
          widget.mediaType, widget.videoId);
      if (!mounted || generation != _generation) return;
      final groups = _qualityGroups(streams);
      setState(() {
        _streams = streams;
        // An explicit refresh may return newly signed URLs. Keep the chosen
        // quality when still announced, not an expired old URL.
        _selected = groups.isEmpty ? null : streams.where((stream) =>
            previous != null && stream.qualityCategory == previous.qualityCategory &&
            stream.label == previous.label).firstOrNull ??
            groups.first.first;
        if (streams.isEmpty) {
          _error = 'El addon no devolvió enlaces HTTPS compatibles.';
        }
      });
    } on AddonCatalogException catch (error) {
      if (mounted && generation == _generation) setState(() {
        _streams = const [];
        _selected = null;
        _error = error.message;
      });
    } catch (_) {
      if (mounted && generation == _generation) setState(() {
        _streams = const [];
        _selected = null;
        _error = 'No se pudieron consultar las calidades.';
      });
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
        if (MareaTv.enabled && _selected != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _playFocus.context != null &&
                ModalRoute.of(context)?.isCurrent == true) _playFocus.requestFocus();
          });
        }
      }
    }
  }

  Future<void> _choose() async {
    if (_acting || _loading || _selected == null) return;
    setState(() => _acting = true);
    try {
      final choice = await showAddonQualityPicker(context, _streams,
          selected: _selected, selectionOnly: true);
      if (mounted && choice != null) setState(() => _selected = choice);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _play() async {
    final selected = _selected;
    if (_acting || _loading || selected == null) return;
    setState(() => _acting = true);
    try {
      await playAddonStream(context, selected, widget.title);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  @override
  void dispose() {
    _generation++;
    _playFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final groups = _qualityGroups(_streams);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton.icon(autofocus: MareaTv.enabled, focusNode: _playFocus,
          onPressed: _loading || _acting || selected == null
              ? null : () => unawaited(_play()),
          icon: const Icon(Icons.play_arrow), label: const Text('Reproducir')),
      if (_loading) ...[
        const SizedBox(height: 8),
        const LinearProgressIndicator(),
        const SizedBox(height: 4),
        const Text('Consultando calidades…'),
      ] else if (selected == null) ...[
        const SizedBox(height: 8),
        Text(_error ?? 'No hay enlaces disponibles.',
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
        TextButton(onPressed: () => unawaited(_load()),
            child: const Text('Volver a consultar')),
      ] else ...[
        const SizedBox(height: 8),
        _AddonPillGrid(groups: groups, selected: selected,
            onSelect: (stream) {
              if (!_acting) setState(() => _selected = stream);
            }),
        const SizedBox(height: 6),
        if (selected.codecLabel != null)
          Text(selected.codecLabel!, style: Theme.of(context).textTheme.bodySmall),
        Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_streams.length > 1)
              TextButton(onPressed: _acting ? null : () => unawaited(_choose()),
                  child: Text('Elegir calidad (${groups.length}) ›')),
            IconButton(tooltip: 'Actualizar enlaces',
                onPressed: _acting ? null : () => unawaited(_load()),
                icon: const Icon(Icons.refresh)),
          ]),
      ],
    ]);
  }
}

List<List<AddonStream>> _qualityGroups(List<AddonStream> streams) {
  final groups = <String, List<AddonStream>>{};
  for (final stream in streams) {
    groups.putIfAbsent(stream.qualityCategory, () => []).add(stream);
  }
  return groups.values.toList()..sort((a, b) {
    final quality = b.first.quality.compareTo(a.first.quality);
    if (quality != 0) return quality;
    return (b.first.hdrLabel != null ? 1 : 0)
        .compareTo(a.first.hdrLabel != null ? 1 : 0);
  });
}

String _qualityLabel(int quality) => switch (quality) {
  2160 => '4K',
  480 => 'SD',
  0 => 'Otra',
  _ => '${quality}p',
};

String? _sizeLabel(BuildContext context, AddonStream stream) {
  final announced = stream.announcedSizeLabel;
  if (announced != null) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    return spanish ? announced.replaceAll('.', ',') : announced.replaceAll(',', '.');
  }
  final bytes = stream.announcedSizeBytes;
  return bytes == null ? null : formatVersionSize(bytes);
}

String _pillDetail(BuildContext context, AddonStream stream) => [
  if (stream.hdrLabel != null) stream.hdrLabel!,
  if (_sizeLabel(context, stream) case final size?) size,
].join(' · ');

class _AddonPillGrid extends StatelessWidget {
  const _AddonPillGrid({
    required this.groups, required this.selected, required this.onSelect,
    this.autofocus = false,
  });
  final List<List<AddonStream>> groups;
  final AddonStream selected;
  final ValueChanged<AddonStream> onSelect;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final pills = [
      for (final group in groups)
        MediaQualityPill(
          key: ValueKey('addon-quality:${group.first.qualityCategory}'),
          label: _qualityLabel(group.first.quality),
          detail: _pillDetail(context,
              group.contains(selected) ? selected : group.first),
          selected: group.contains(selected),
          autofocus: autofocus && group.contains(selected),
          onTap: () => onSelect(group.contains(selected) ? selected : group.first),
        ),
    ];
    // Match the native library quality cards, with horizontal scrolling for
    // unusually many qualities or narrow/accessibility-scaled screens.
    return LayoutBuilder(builder: (context, constraints) {
      final narrow = constraints.maxWidth < 320 ||
          MediaQuery.textScalerOf(context).scale(14) > 18;
      if (pills.length <= 4 && (!narrow || pills.length <= 2)) {
        return Row(children: [
          for (var i = 0; i < pills.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: pills[i]),
          ],
        ]);
      }
      return SingleChildScrollView(scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none, child: Row(children: [
          for (var i = 0; i < pills.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            SizedBox(width: 132, child: pills[i]),
          ],
        ]));
    });
  }
}

Future<void> playAddonStream(BuildContext context, AddonStream stream, String label) async {
  await Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => _AddonVideo(uri: stream.uri, label: label),
  ));
}

/// Pick a quality/version purely from the provider's announced metadata.
/// The caller may use this to select without playback, or to confirm play.
Future<AddonStream?> showAddonQualityPicker(BuildContext context,
    List<AddonStream> streams, {AddonStream? selected, bool selectionOnly = false}) {
  if (streams.isEmpty) return Future.value();
  return showModalBottomSheet<AddonStream>(
    context: context, showDragHandle: true, isScrollControlled: true,
    builder: (_) => _AddonQualitySheet(
      streams: streams, selected: selected, selectionOnly: selectionOnly,
    ),
  );
}

class _AddonQualitySheet extends StatefulWidget {
  const _AddonQualitySheet({required this.streams, this.selected,
    required this.selectionOnly});
  final List<AddonStream> streams;
  final AddonStream? selected;
  final bool selectionOnly;

  @override
  State<_AddonQualitySheet> createState() => _AddonQualitySheetState();
}

class _AddonQualitySheetState extends State<_AddonQualitySheet> {
  late final groups = _qualityGroups(widget.streams);
  late var selected = widget.streams.contains(widget.selected)
      ? widget.selected! : groups.first.first;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: FractionallySizedBox(heightFactor: .75, child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Elegir calidad', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        _AddonPillGrid(groups: groups, selected: selected,
            autofocus: MareaTv.enabled,
            onSelect: (stream) => setState(() => selected = stream)),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: () => Navigator.pop(context, selected),
            icon: Icon(widget.selectionOnly ? Icons.check_rounded : Icons.play_arrow),
            label: Text(widget.selectionOnly ? 'Seleccionar' : 'Reproducir')),
        const SizedBox(height: 8),
        Text('Versiones de esta calidad',
            style: Theme.of(context).textTheme.bodySmall),
        Expanded(child: ListView(
          children: [
            for (final stream in widget.streams.where((s) =>
                s.qualityCategory == selected.qualityCategory))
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
