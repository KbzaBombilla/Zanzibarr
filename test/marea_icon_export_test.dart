// Exports the «Marea alta» master icon (and a preview sheet) as PNG.
// Run: GENERATE_MAREA_ICONS=1 flutter test test/marea_icon_export_test.dart --update-goldens
// then: python tools/generate_icons.py  (writes every platform's icon files).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/theme/marea_theme.dart';

final _enabled = Platform.environment['GENERATE_MAREA_ICONS'] == '1';

void main() {
  testWidgets('master icon 1024', (tester) async {
    tester.view.physicalSize = const Size(1024, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: MareaAppIcon(size: 1024)),
      ),
    );
    await expectLater(
      find.byType(MareaAppIcon),
      matchesGoldenFile('../design_previews/marea_icon/marea-icon-1024.png'),
    );
  }, skip: !_enabled);

  testWidgets('mark preview', (tester) async {
    tester.view.physicalSize = const Size(720, 240);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            for (final light in [false, true])
              Expanded(
                child: ColoredBox(
                  color: light ? MareaColors.sand : MareaColors.abyss,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      MareaMark(size: 64),
                      MareaMark(size: 28),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: MareaColors.coral,
                          shape: BoxShape.circle,
                        ),
                        child: SizedBox.square(
                          dimension: 56,
                          child: Center(
                            child: MareaMark(
                              size: 26,
                              waveColor: Color(0xFF8C3D24),
                              playColor: MareaColors.onCoral,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    await expectLater(
      find.byType(Row).first,
      matchesGoldenFile('../design_previews/marea_icon/marea-mark-preview.png'),
    );
  }, skip: !_enabled);

  testWidgets('android tv banner 640x360', (tester) async {
    // Noto Sans, bundled with the app (OFL).
    final font = File('assets/fonts/subtitle.ttf').readAsBytesSync();
    await (FontLoader(
      'MareaBanner',
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Container(
          key: const ValueKey('banner'),
          width: 640,
          height: 360,
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(-0.7, -0.9),
              radius: 1.3,
              colors: [Color(0xFF1F4152), Color(0xFF0F1A24), Color(0xFF090D12)],
              stops: [0, 0.5, 1],
            ),
          ),
          child: const Row(
            children: [
              SizedBox(width: 64),
              ClipRRect(
                borderRadius: BorderRadius.all(Radius.circular(46)),
                child: MareaAppIcon(size: 200),
              ),
              SizedBox(width: 36),
              Text(
                'Marea',
                style: TextStyle(
                  fontFamily: 'MareaBanner',
                  fontSize: 92,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -2,
                  color: MareaColors.foam,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await expectLater(
      find.byKey(const ValueKey('banner')),
      matchesGoldenFile('../design_previews/marea_icon/tv-banner-640x360.png'),
    );
  }, skip: !_enabled);

  test('the master icon is always exported at 1024 px', () {
    expect(const MareaAppIcon().size, 1024);
  });
}
