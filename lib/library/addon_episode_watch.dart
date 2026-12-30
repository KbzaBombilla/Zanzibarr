import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../player/playback_history.dart';
import 'addon_catalog_client.dart';

/// External episode marks use the same profile-scoped watched store as the
/// library, but in a separate non-NZB namespace. No manifest credentials,
/// video URLs or guesses from title names enter the persisted identity.
///
/// ProfileSync retains non-R2 entries in the active profile's local state;
/// they are not submitted as a fake cloud NZB or shared across profiles.
class AddonEpisodeWatchStore {
  AddonEpisodeWatchStore({
    required Uri manifestUri,
    required AddonManifest manifest,
    required this.title,
    WatchedEpisodeStore? store,
  }) : _store = store ?? WatchedEpisodeStore(),
       _provider = _hash([
         manifestUri.origin,
         if (manifest.id != null) ['declared-id', manifest.id]
         else ['installation', _hash(manifestUri.toString())],
       ]);

  final AddonTitle title;
  final WatchedEpisodeStore _store;
  final String _provider;

  static const prefix = 'marea-addon-episode:v1:';
  static String _hash(Object value) =>
      sha256.convert(utf8.encode(jsonEncode(value))).toString();

  String keyFor(AddonEpisode episode) => prefix + _hash([
    _provider, title.type, title.id, episode.season, episode.episode,
  ]);

  Future<Set<String>> load() async => {
    for (final entry in await _store.load())
      if (entry.nzbPath.startsWith(prefix)) entry.nzbPath,
  };

  Future<void> setWatched(Iterable<AddonEpisode> episodes,
      {required bool watched}) => _store.setPathsWatched({
        for (final episode in episodes)
          keyFor(episode): '${title.name} · ${episode.season}x${episode.episode.toString().padLeft(2, '0')}',
      }, watched: watched);
}
