// Trailers in castellano only (proposal C1): pick the Spain-Spanish trailer
// from TMDB, cache the answer for a week, and show a single «Ver tráiler»
// button that is absent when there is no castellano trailer.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../theme/marea_theme.dart';
import 'catalog_service.dart';
import 'trailer_screen.dart';

final _latinoName = RegExp(
  r'\b(latino|latinoamérica|latinoamerica|latam|lat|méxico|mexico|argentina|doblaje latino|español latino)\b',
  caseSensitive: false,
);
final _castilianName = RegExp(
  r'\b(castellano|españa|espana|doblado al castellano|en español de españa)\b',
  caseSensitive: false,
);

/// The castellano trailer among [videos], or null. Latin-American Spanish,
/// other languages, clips and featurettes are never picked. Order: castellano
/// confirmed (country ES or the name says so), official, Trailer over Teaser.
CatalogVideo? pickCastilianTrailer(List<CatalogVideo> videos) {
  final candidates = <CatalogVideo>[];
  for (final v in videos) {
    if (v.language != 'es') continue;
    if (!v.isYouTube && v.site != 'Vimeo') continue;
    if (v.type != 'Trailer' && v.type != 'Teaser') continue;
    final country = v.country?.toUpperCase();
    if (country != null && country.isNotEmpty && country != 'ES') continue;
    if (_latinoName.hasMatch(v.name)) continue;
    // Do not label an unconfirmed Spanish dub as Spain Spanish.
    if (country != 'ES' && !_castilianName.hasMatch(v.name)) continue;
    candidates.add(v);
  }
  if (candidates.isEmpty) return null;
  int score(CatalogVideo v) =>
      (v.country?.toUpperCase() == 'ES' || _castilianName.hasMatch(v.name)
          ? 100
          : 0) +
      (v.official ? 10 : 0) +
      (v.type == 'Trailer' ? 5 : 0);
  var best = candidates.first;
  for (final v in candidates.skip(1)) {
    if (score(v) > score(best)) best = v;
  }
  return best;
}

/// Looks the trailer up on TMDB and remembers the answer (also "none") for a
/// week, so details screens do not ask TMDB again on every visit.
class CastilianTrailers {
  CastilianTrailers({
    CatalogService? service,
    this.directory,
    DateTime Function()? now,
  }) : _service = service ?? CatalogService(),
       _now = now ?? DateTime.now;

  static final shared = CastilianTrailers();

  static const ttl = Duration(days: 7);
  static const negativeTtl = Duration(hours: 6);

  final CatalogService _service;
  final Directory? directory;
  final DateTime Function() _now;
  Map<String, dynamic>? _cache;
  final _pending = <String, Future<CatalogVideo?>>{};

  Future<File> _file() async {
    final root = directory ?? await getApplicationSupportDirectory();
    return File('${root.path}${Platform.pathSeparator}trailers_es_v2.json');
  }

  Future<Map<String, dynamic>> _load() async {
    if (_cache != null) return _cache!;
    try {
      final file = await _file();
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) return _cache = decoded;
      }
    } catch (_) {}
    return _cache = {};
  }

  Future<void> _save() async {
    try {
      await (await _file()).writeAsString(jsonEncode(_cache));
    } catch (_) {
      // A cache that cannot be written only costs a TMDB request.
    }
  }

  /// [mediaType] is `movie` or `tv` (series: the series trailer, never an
  /// episode's).
  Future<CatalogVideo?> find(String mediaType, int tmdbId) {
    final key = '$mediaType:$tmdbId';
    return _pending[key] ??= _find(key, mediaType, tmdbId).whenComplete(() {
      _pending.remove(key);
    });
  }

  Future<CatalogVideo?> _find(String key, String mediaType, int tmdbId) async {
    final cache = await _load();
    final entry = cache[key];
    if (entry is Map) {
      final at = entry['at'];
      if (at is int &&
          _now().difference(DateTime.fromMillisecondsSinceEpoch(at)) <
              (entry['video'] == null ? negativeTtl : ttl)) {
        final video = entry['video'];
        return video == null ? null : CatalogVideo.fromTmdb(video);
      }
    }
    // A changed TMDB API key must take effect without restarting the app.
    await _service.ensureReady();
    await _service.reloadSettings();
    final videos = await _service.videos(mediaType, tmdbId, language: 'es-ES');
    // No answer (offline, no TMDB key): do not cache, try again next time.
    if (videos == null) return null;
    final pick = pickCastilianTrailer(videos);
    cache[key] = {
      'at': _now().millisecondsSinceEpoch,
      'video': pick == null
          ? null
          : {
              'key': pick.key,
              'site': pick.site,
              'type': pick.type,
              'name': pick.name,
              'official': pick.official,
              'iso_639_1': pick.language,
              'iso_3166_1': pick.country,
            },
    };
    await _save();
    return pick;
  }
}

String _t(BuildContext context, String es, String en) =>
    Localizations.localeOf(context).languageCode == 'es' ? es : en;

/// «Ver tráiler · ES» button; renders nothing until a castellano trailer is
/// found, and nothing at all when there is none.
class CastilianTrailerButton extends StatefulWidget {
  const CastilianTrailerButton({
    super.key,
    required this.mediaType,
    required this.tmdbId,
    this.title,
    this.lookup,
  });

  final String mediaType;
  final int? tmdbId;
  final String? title;
  final CastilianTrailers? lookup;

  @override
  State<CastilianTrailerButton> createState() => _CastilianTrailerButtonState();
}

class _CastilianTrailerButtonState extends State<CastilianTrailerButton> {
  Future<CatalogVideo?>? _future;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(CastilianTrailerButton old) {
    super.didUpdateWidget(old);
    if (old.tmdbId != widget.tmdbId || old.mediaType != widget.mediaType ||
        old.lookup != widget.lookup) {
      _resolve();
    }
  }

  void _resolve() {
    final id = widget.tmdbId;
    _future = id == null
        ? null
        : (widget.lookup ?? CastilianTrailers.shared).find(
            widget.mediaType,
            id,
          );
  }

  @override
  Widget build(BuildContext context) {
    final future = _future;
    if (future == null) return const SizedBox.shrink();
    return FutureBuilder<CatalogVideo?>(
      future: future,
      builder: (context, snapshot) {
        // FutureBuilder retains old data when the title changes. Do not
        // briefly show a trailer belonging to a different title.
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        final video = snapshot.data;
        if (video == null) return const SizedBox.shrink();
        final teaser = video.type == 'Teaser';
        final label = teaser
            ? _t(context, 'Ver teaser', 'Watch teaser')
            : _t(context, 'Ver tráiler', 'Watch trailer');
        final kind = teaser
            ? 'Teaser'
            : video.official
            ? _t(context, 'Tráiler oficial', 'Official trailer')
            : _t(context, 'Tráiler', 'Trailer');
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(
            label:
                '$kind ${_t(context, 'en castellano', 'in Spanish (Spain)')}',
            button: true,
            excludeSemantics: true,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      TrailerScreen(video: video, title: widget.title),
                ),
              ),
              icon: const Icon(Icons.movie_filter_outlined),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: MareaColors.lagoon.withValues(alpha: 0.7),
                      ),
                    ),
                    child: const Text(
                      'ES',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: MareaColors.lagoon,
                      ),
                    ),
                  ),
                ],
              ),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            ),
          ),
        );
      },
    );
  }
}
