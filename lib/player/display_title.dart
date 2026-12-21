// Human titles for everything the viewer sees while playing (player bar,
// loading screen, status lines, tabs, Chromecast, the phone remote).
// Never a file name, an extension, a release tag or a URL: those stay only in
// "Información técnica" and in internal keys (history, subtitles).
import '../library/local_library.dart';
import '../metadata/metadata_service.dart';

/// "Faro norte", or "Mareas vivas · T1 · E3" for an episode.
String formatPlaybackTitle({
  required String title,
  int? season,
  int? episode,
  String languageCode = 'es',
}) {
  final clean = title.trim();
  if (season == null || episode == null) return clean;
  final s = languageCode == 'es' ? 'T' : 'S';
  final tag = '$s$season · E$episode';
  return clean.isEmpty ? tag : '$clean · $tag';
}

/// Title from a raw stream or release name: drops folders, extensions and
/// technical tags ("Faro.Norte.2022.2160p.WEB-DL.DV-GRP.mkv" → "Faro Norte").
/// Returns '' when nothing readable is left.
String playbackTitleFromName(String raw, {String languageCode = 'es'}) {
  var name = raw.split(RegExp(r'[?#]')).first;
  name =
      name.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty).lastOrNull ?? '';
  try {
    name = Uri.decodeComponent(name);
  } catch (_) {
    // A stray "%" in a release name: keep it as it is.
  }
  name = name.replaceAll(
    RegExp(r'(?:\.(?:nzb|mkv|mp4|m4v|avi|ts|m2ts|webm|mov))+$', caseSensitive: false),
    '',
  );
  if (name.isEmpty || RegExp(r'^[a-f0-9]{16,}$', caseSensitive: false).hasMatch(name)) return '';
  final parsed = parseLibraryRelease(name);
  if (parsed.season != null && parsed.episode != null) {
    return formatPlaybackTitle(
      title: parsed.seriesTitle ?? '',
      season: parsed.season,
      episode: parsed.episode,
      languageCode: languageCode,
    );
  }
  return MetadataService.parseRelease(name).title.trim();
}

/// Title for an NZB of the library, or from its name when it is not there.
/// [streamName] (the file inside the NZB) refines season packs, where the
/// NZB itself names the whole season.
Future<String> resolvePlaybackTitle(
  String nzbPath, {
  String? streamName,
  String languageCode = 'es',
  LocalLibraryStore? store,
}) async {
  LocalLibraryItem? item;
  try {
    item = await (store ?? LocalLibraryStore.shared).itemAtPath(nzbPath);
  } catch (_) {}
  final fromStream = streamName == null
      ? null
      : parseLibraryRelease(streamName.split(RegExp(r'[\\/]')).last);
  if (item != null) {
    final season = item.season ?? fromStream?.season;
    final episode = item.episode ?? fromStream?.episode;
    var name = item.title.trim();
    // Reborn episode names may contain only an episode title and TMDB ID.
    // Reuse cached metadata rather than displaying a naked episode code.
    if (item.tmdbId != null && (name.isEmpty || item.isEpisode)) {
      try {
        final data = await MetadataService.shared.lookupById(
          tmdbId: item.tmdbId!,
          mediaType: item.isEpisode ? 'tv' : 'movie',
          language: languageCode,
        ).timeout(const Duration(seconds: 5));
        final resolvedName = data?.title?.trim();
        if (resolvedName != null && resolvedName.isNotEmpty) name = resolvedName;
      } catch (_) {}
    }
    if (name.isEmpty) name = fromStream?.seriesTitle ?? '';
    if (name.isNotEmpty || (season != null && episode != null)) {
      return formatPlaybackTitle(
        title: name,
        season: season,
        episode: episode,
        languageCode: languageCode,
      );
    }
  }
  if (streamName != null) {
    final title = playbackTitleFromName(streamName, languageCode: languageCode);
    if (title.isNotEmpty) return title;
  }
  return playbackTitleFromName(nzbPath, languageCode: languageCode);
}


/// Expand the compact player-bar code into a clearly readable episode banner.
String nowWatchingTitle(String title, {String languageCode = 'es'}) {
  final match = RegExp(r'^(?:(.*?) · )?[TS](\d+) · E(\d+)$').firstMatch(title);
  if (match == null) return title;
  final name = match.group(1) ?? '';
  final season = int.parse(match.group(2)!);
  final episode = int.parse(match.group(3)!);
  final number = episode.toString().padLeft(2, '0');
  final label = languageCode == 'es'
      ? 'Capítulo $number · Temporada $season'
      : 'Episode $number · Season $season';
  return name.isEmpty ? label : '$name · $label';
}
