import '../../library/local_library.dart';

/// Manual suggestion only, not a detected credits marker. Very short clips
/// get no early offer; the native completion event still starts the countdown.
bool shouldOfferTvNextEpisode(Duration position, Duration duration) =>
    duration >= const Duration(minutes: 5) &&
    position >= duration - const Duration(seconds: 40) &&
    position <= duration;

/// Pack entries need episode evidence; never infer a next chapter from two
/// arbitrary movie files. Explicit season and title must agree.
bool isTvNextEpisode(String current, String next) {
  final a = parseLibraryRelease(current.split(RegExp(r'[\\/]')).last);
  final b = parseLibraryRelease(next.split(RegExp(r'[\\/]')).last);
  if (a.episode != null && b.episode != null) {
    final sameSeries = a.tmdbId != null && b.tmdbId != null
        ? a.tmdbId == b.tmdbId
        : (a.seriesTitle ?? '').trim().isNotEmpty &&
            (a.seriesTitle ?? '').toLowerCase() ==
                (b.seriesTitle ?? '').toLowerCase();
    return sameSeries && a.season == b.season && b.episode == a.episode! + 1;
  }
  // An explicitly episode-numbered pack (e01.mkv, e02.mkv).
  final numbered = RegExp(r'^e(?:p(?:isode)?)?[ ._-]*(\d+)\.[a-z0-9]+$', caseSensitive: false);
  final first = numbered.firstMatch(current.split(RegExp(r'[\\/]')).last);
  final second = numbered.firstMatch(next.split(RegExp(r'[\\/]')).last);
  return first != null && second != null &&
      int.parse(second.group(1)!) == int.parse(first.group(1)!) + 1;
}
