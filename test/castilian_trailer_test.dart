import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zanzibarr/catalog/trailer_screen.dart';
import 'package:zanzibarr/catalog/castilian_trailer.dart';
import 'package:zanzibarr/catalog/catalog_service.dart';
import 'package:zanzibarr/l10n/app_localizations.dart';
import 'package:zanzibarr/metadata/metadata_service.dart'
    show MetadataSettings, MetadataSettingsStore;

class _FakeSettingsStore extends MetadataSettingsStore {
  @override
  Future<MetadataSettings> load() async =>
      const MetadataSettings(tmdbApiKey: 'k');
}

CatalogVideo _v(
  String key, {
  String type = 'Trailer',
  String? lang = 'es',
  String? country,
  String name = '',
  bool official = false,
}) => CatalogVideo(
  key: key,
  site: 'YouTube',
  type: type,
  name: name,
  official: official,
  language: lang,
  country: country,
);

void main() {
  test('mobile uses the official page and falls back when necessary', () async {
    final modes = <LaunchMode>[];
    final result = await openMobileTrailer(_v('abc', country: 'ES'),
      launcher: (uri, mode) async {
        expect(uri.host, 'www.youtube.com');
        expect(uri.queryParameters['v'], 'abc');
        modes.add(mode);
        return mode == LaunchMode.externalApplication;
      });
    expect(result, isTrue);
    expect(modes, [LaunchMode.inAppBrowserView, LaunchMode.externalApplication]);
  });

  test('mobile stops at a successful in-app browser launch', () async {
    final modes = <LaunchMode>[];
    expect(await openMobileTrailer(_v('abc'), launcher: (_, mode) async {
      modes.add(mode); return true;
    }), isTrue);
    expect(modes, [LaunchMode.inAppBrowserView]);
  });

  test('mobile handles unavailable browser without throwing', () async {
    expect(await openMobileTrailer(_v('abc'), launcher: (_, __) async {
      throw StateError('unavailable');
    }), isFalse);
  });

  group('pickCastilianTrailer', () {
    test('unconfirmed Spanish is not presented as castellano', () {
      expect(pickCastilianTrailer([_v('unknown')]), isNull);
    });
    test('Spain beats Latin America, official beats unofficial', () {
      final pick = pickCastilianTrailer([
        _v('mx', country: 'MX', official: true),
        _v('es-unofficial', country: 'ES'),
        _v('es-official', country: 'ES', official: true),
      ]);
      expect(pick?.key, 'es-official');
    });

    test('latino in the name is never picked, even without a country', () {
      expect(
        pickCastilianTrailer([
          _v('a', name: 'Tráiler oficial (Doblaje latino)'),
        ]),
        isNull,
      );
      expect(
        pickCastilianTrailer([_v('a', name: 'Trailer Español Latino')]),
        isNull,
      );
    });

    test('other languages, clips and featurettes are ignored', () {
      expect(
        pickCastilianTrailer([
          _v('en', lang: 'en', country: 'US', official: true),
          _v('clip', type: 'Clip', country: 'ES'),
          _v('feat', type: 'Featurette', country: 'ES'),
        ]),
        isNull,
      );
    });

    test('trailer beats teaser; teaser when it is all there is', () {
      expect(
        pickCastilianTrailer([
          _v('t', type: 'Teaser', country: 'ES', official: true),
          _v('tr', country: 'ES', official: true),
        ])?.key,
        'tr',
      );
      expect(
        pickCastilianTrailer([_v('t', type: 'Teaser', country: 'ES')])?.key,
        't',
      );
    });

    test('name saying castellano wins over an unknown country', () {
      expect(
        pickCastilianTrailer([
          _v('plain'),
          _v('cast', name: 'Tráiler en castellano'),
        ])?.key,
        'cast',
      );
    });
  });

  group('CastilianTrailers', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('trailers_es'));
    tearDown(() => dir.deleteSync(recursive: true));

    CatalogService service(List<Uri> seen, {int status = 200}) =>
        CatalogService(
          store: _FakeSettingsStore(),
          client: MockClient((request) async {
            seen.add(request.url);
            return http.Response(
              jsonEncode({
                'results': [
                  {
                    'key': 'abc',
                    'site': 'YouTube',
                    'type': 'Trailer',
                    'official': true,
                    'iso_639_1': 'es',
                    'iso_3166_1': 'ES',
                    'name': 'Tráiler oficial',
                  },
                ],
              }),
              status,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        );

    test('asks TMDB in es-ES once and caches for a week', () async {
      final seen = <Uri>[];
      var now = DateTime(2026, 12, 1);
      final lookup = CastilianTrailers(
        service: service(seen),
        directory: dir,
        now: () => now,
      );
      expect((await lookup.find('movie', 603))?.key, 'abc');
      expect(seen.single.path, '/3/movie/603/videos');
      expect(seen.single.queryParameters['language'], 'es-ES');
      expect(seen.single.queryParameters['include_video_language'], 'es');

      // A new instance reads the file cache: no new request.
      final again = CastilianTrailers(
        service: service(seen),
        directory: dir,
        now: () => now,
      );
      expect((await again.find('movie', 603))?.key, 'abc');
      expect(seen, hasLength(1));

      now = now.add(const Duration(days: 8));
      expect((await again.find('movie', 603))?.key, 'abc');
      expect(seen, hasLength(2));
    });

    test('a failed request is not cached', () async {
      final seen = <Uri>[];
      final lookup = CastilianTrailers(
        service: service(seen, status: 500),
        directory: dir,
      );
      expect(await lookup.find('tv', 1), isNull);
      expect(await lookup.find('tv', 1), isNull);
      expect(seen, hasLength(2));
    });
  });

  testWidgets('button shows only when there is a castellano trailer', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('trailers_btn');
    addTearDown(() => dir.deleteSync(recursive: true));
    Widget app(int? id) => MaterialApp(
      locale: const Locale('es'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: CastilianTrailerButton(
          mediaType: 'movie',
          tmdbId: id,
          lookup: CastilianTrailers(
            service: CatalogService(
              store: _FakeSettingsStore(),
              client: MockClient(
                (_) async => http.Response(
                  jsonEncode({
                    'results': [
                      {
                        'key': 'k',
                        'site': 'YouTube',
                        'type': 'Trailer',
                        'iso_639_1': 'es',
                        'iso_3166_1': id == 1 ? 'ES' : 'MX',
                      },
                    ],
                  }),
                  200,
                ),
              ),
            ),
            directory: dir,
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.pumpWidget(app(1));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(find.text('Ver tráiler'), findsOneWidget);
    expect(find.text('ES'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.pumpWidget(app(2));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(find.text('Ver tráiler'), findsNothing);
  });
}
