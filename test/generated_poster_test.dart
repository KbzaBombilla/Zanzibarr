import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/catalog/catalog_widgets.dart';

void main() {
  test('a title always gets the same tone, titles vary', () {
    expect(mareaPosterTone('Faro norte'), mareaPosterTone('FARO NORTE'));
    final tones = {
      for (final t in [
        'Bajamar',
        'Coral',
        'Faro norte',
        'Resaca',
        'Corrientes',
        'Puerto viejo',
      ])
        mareaPosterTone(t),
    };
    expect(tones.length, greaterThan(2));
  });

  testWidgets('missing art becomes a generated poster, not a grey icon box', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            height: 180,
            child: CatalogPoster(
              path: null,
              icon: Icons.movie_outlined,
              title: 'Faro norte',
              year: 2022,
            ),
          ),
        ),
      ),
    );
    expect(find.byType(MareaGeneratedPoster), findsOneWidget);
    // The title is painted: no duplicate Text next to the card caption.
    expect(find.text('Faro norte'), findsNothing);
  });

  testWidgets('without a title the old icon placeholder stays', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CatalogPoster(path: null, icon: Icons.movie_outlined),
      ),
    );
    expect(find.byType(MareaGeneratedPoster), findsNothing);
    expect(find.byIcon(Icons.movie_outlined), findsOneWidget);
  });
}
