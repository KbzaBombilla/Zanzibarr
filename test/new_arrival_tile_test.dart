import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/catalog/catalog_widgets.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';

void main() {
  testWidgets('arrival row replaces fallback with loaded poster and keeps date and tap', (tester) async {
    final pending = Completer<MediaMetadata?>();
    var opened = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NewArrivalTile(
      metadata: pending.future, title: 'Local movie', subtitle: '22/12/2026',
      icon: Icons.movie_outlined, onTap: () => opened = true,
    ))));
    expect(tester.widget<CatalogPoster>(find.byType(CatalogPoster)).path, isNull);
    pending.complete(const MediaMetadata(title: 'Real movie', posterPath: '/movie.jpg'));
    await tester.pumpAndSettle();
    expect(tester.widget<CatalogPoster>(find.byType(CatalogPoster)).path,
        'https://image.tmdb.org/t/p/w185/movie.jpg');
    expect(find.text('Real movie'), findsWidgets);
    expect(find.text('22/12/2026'), findsOneWidget);
    await tester.tap(find.byType(ListTile));
    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('series arrival uses cached poster and retains episode count on failure', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NewArrivalTile(
      metadata: Future<MediaMetadata?>.value(),
      initialMetadata: const MediaMetadata(title: 'Series', posterPath: '/series.jpg'),
      title: 'Local series', subtitle: '2 capítulos · 22/12/2026',
      icon: Icons.tv_rounded, onTap: () {},
    ))));
    await tester.pumpAndSettle();
    final poster = tester.widget<CatalogPoster>(find.byType(CatalogPoster));
    expect(poster.path, 'https://image.tmdb.org/t/p/w185/series.jpg');
    expect(poster.icon, Icons.tv_rounded);
    expect(find.text('2 capítulos · 22/12/2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
