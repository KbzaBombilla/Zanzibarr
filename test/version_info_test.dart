import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/l10n/app_localizations.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/version_info.dart';
import 'package:zanzibarr/library/version_picker.dart';

LocalLibraryItem _item(String release) => LocalLibraryItem(
  nzbPath: '/lib/$release.nzb',
  releaseName: release,
  title: 'Faro norte',
  year: 2022,
  imported: true,
);

void main() {
  group('VersionInfo.parse', () {
    test('4K Dolby Vision Atmos castellano remux', () {
      final v = VersionInfo.parse(
        'Faro.Norte.2022.2160p.UHD.BluRay.REMUX.DV.HDR10.HEVC.TrueHD.Atmos.7.1.CASTELLANO-GRP (58,3 GB)',
      );
      expect(v.rank, 4);
      expect(v.resolution, '4K');
      expect(v.dolbyVision, isTrue);
      expect(v.hdr, 'HDR10');
      expect(v.codec, 'HEVC');
      expect(v.audioFormat, 'TrueHD');
      expect(v.atmos, isTrue);
      expect(v.channels, '7.1');
      expect(v.source, 'Remux');
      expect(v.audio, VersionAudio.castellano);
      expect(v.sizeBytes, closeTo(58.3 * (1 << 30), 1 << 20));
    });

    test('recognizes alternative resolution tags and cropped dimensions', () {
      for (final tag in ['4K', '4 K', '2160 p', 'Ultra-HD', 'UHD',
          '3840x2160', '3840×1608', '4096x1716', '[2160]', 'calidad:2160', '2160pDV', '4KHDR10']) {
        expect(VersionInfo.parse('Sample $tag HEVC DV').resolution, '4K',
            reason: tag);
      }
      for (final tag in ['1080 p', 'Full-HD', 'FHD', '1920x804', '[1080]']) {
        expect(VersionInfo.parse('Sample $tag H.264').resolution, '1080p',
            reason: tag);
      }
      expect(VersionInfo.parse('Sample 1280x720').resolution, '720p');
      expect(VersionInfo.parse('Sample 2026 DV HDR10 HEVC').resolution, isNull);
      expect(VersionInfo.parse('Sample 2160 HEVC').resolution, isNull);
      expect(VersionInfo.parse('Sample (2,43 G)').sizeBytes,
          closeTo(2.43 * (1 << 30), 1 << 20));
    });

    test('dual, latino, VOSE, multi and unknown', () {
      expect(
        VersionInfo.parse('Faro.Norte.1080p.DUAL.x265').audio,
        VersionAudio.dual,
      );
      expect(
        VersionInfo.parse('Faro Norte [spa,eng] 1080p').audio,
        VersionAudio.dual,
      );
      expect(
        VersionInfo.parse('Faro.Norte.1080p.LATINO.x264').audio,
        VersionAudio.latino,
      );
      expect(
        VersionInfo.parse('Faro.Norte.1080p.VOSE.x264').audio,
        VersionAudio.vose,
      );
      expect(
        VersionInfo.parse('Faro.Norte.1080p.MULTI.SPA.x264').audio,
        VersionAudio.multi,
      );
      expect(
        VersionInfo.parse('Faro.Norte.1080p.WEB.x264-GRP').audio,
        VersionAudio.unknown,
      );
    });

    test('Latin Spanish with English is not labelled Castilian dual', () {
      expect(VersionInfo.parse('Sample 1080p [spa,eng] LATINO').audio,
          VersionAudio.latino);
    });

    test('codec, source and channels', () {
      final v = VersionInfo.parse('Faro.Norte.1080p.WEB-DL.DDP5.1.H.264-GRP');
      expect(v.codec, 'H.264');
      expect(v.source, 'WEB-DL');
      expect(v.audioFormat, 'DD+');
      expect(v.channels, '5.1');
      expect(v.broadlyCompatible, isTrue);
    });

    test('words in titles are not languages', () {
      // "es"/"en" inside titles must not mark Spanish/English audio.
      expect(
        VersionInfo.parse('Lo.Que.Es.En.Verdad.1080p.x264').audio,
        VersionAudio.unknown,
      );
    });
  });

  test('quality groups select one per resolution and ignore unknown when known', () {
    final versions = [
      _item('Sample.1080p.CASTELLANO.x264 (4,2 GB)'),
      _item('Sample.1080p.CASTELLANO.x264 (3,9 GB)'),
      _item('Sample.2160p.DV.HEVC.LATINO (15 GB)'),
      _item('Sample.2160p.DV.HEVC.CASTELLANO (12 GB)'),
      _item('Sample.2160p.HEVC.CASTELLANO'),
      _item('Sample.DV.HEVC'),
    ];
    final groups = groupedQualityVersions(versions);
    expect(groups.length, 2);
    expect(groups.first.first.releaseName, contains('4,2 GB'));
    expect(groups[1].first.releaseName, contains('CASTELLANO'));
    expect(groups.expand((g) => g).length, 5);
    expect(visibleQualityVersions(versions).map((v) => versionInfoFor(v).rank),
        [3, 4]);
    expect(groups[1].first.releaseName, contains('12 GB'));
    expect(VersionInfo.parse('Sample.DV.HEVC', observedRank: 4).qualityLabel, '4K HDR');
    expect(VersionInfo.parse('Sample.DV.HEVC').resolution, isNull);
  });

  test('unknown-only releases have one fallback without claiming 4K', () {
    final versions = [
      _item('Sample.DV.HEVC.CASTELLANO (13 GB)'),
      _item('Sample.HEVC.CASTELLANO (10 GB)'),
    ];
    final heads = visibleQualityVersions([...versions, versions.first]);
    expect(heads, hasLength(1));
    expect(heads.single, versions.first);
    expect(versionInfoFor(heads.single).rank, 0);
    expect(groupedQualityVersions([...versions, versions.first]).single,
        hasLength(2));
    expect(visibleQualityVersions([]), isEmpty);
  });

  group('versionBadges', () {
    test('one version gets no badge', () {
      expect(versionBadges([VersionInfo.parse('Faro.1080p')]).single, isEmpty);
    });

    test('Spanish audio wins the recommendation over a better original', () {
      final infos = [
        VersionInfo.parse('Faro.2160p.DV.HEVC.VOSE (24 GB)'),
        VersionInfo.parse('Faro.1080p.DUAL.HEVC (8,2 GB)'),
        VersionInfo.parse('Faro.1080p.CASTELLANO.x264 (4,5 GB)'),
      ];
      final b = versionBadges(infos);
      expect(b[1], contains(VersionBadge.recommended));
      expect(b[0], contains(VersionBadge.best));
      expect(
        b[2],
        anyOf(
          contains(VersionBadge.lightest),
          contains(VersionBadge.compatible),
        ),
      );
    });

    test('phones prefer 1080p over 4K with the same audio', () {
      final infos = [
        VersionInfo.parse('Faro.2160p.HDR.HEVC.DUAL'),
        VersionInfo.parse('Faro.1080p.HEVC.DUAL'),
      ];
      expect(
        versionBadges(infos, maxRank: 3)[1],
        contains(VersionBadge.recommended),
      );
      expect(versionBadges(infos, maxRank: 3)[0], contains(VersionBadge.best));
      expect(
        versionBadges(infos, maxRank: 4)[0],
        contains(VersionBadge.recommended),
      );
    });
  });

  testWidgets('picker shows cards with badges and returns the tapped version', (
    tester,
  ) async {
    final versions = [
      _item('Faro.Norte.2022.2160p.DV.Atmos.HEVC.VOSE'),
      _item('Faro.Norte.2022.1080p.DUAL.HEVC'),
      _item('Faro.Norte.2022.1080p.DUAL.HEVC (3 GB)'),
      _item('Faro.Norte.2022.DV.HEVC.DUAL (13 GB)'),
    ];
    LocalLibraryItem? picked;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                picked = await showVersionPicker(context, versions: versions);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Recomendada'), findsOneWidget);
    expect(find.text('Mejor calidad'), findsOneWidget);
    expect(find.text('Dolby Vision'), findsOneWidget);
    expect(find.text('Atmos'), findsOneWidget);
    expect(find.textContaining('Otras versiones'), findsNothing);
    expect(find.text('1080p'), findsOneWidget);
    expect(find.text('4K HDR'), findsOneWidget);
    expect(find.text('Resolución no indicada'), findsNothing);
    // The release name itself is never shown on the cards.
    expect(find.textContaining('Faro.Norte'), findsNothing);
    await tester.tap(find.text('4K HDR'));
    await tester.pumpAndSettle();
    expect(picked?.releaseName, contains('2160p'));
  });
}
