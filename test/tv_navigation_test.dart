import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/main.dart';
import 'package:zanzibarr/accounts/account_service.dart';
import 'package:zanzibarr/player/media_preferences.dart';
import 'package:zanzibarr/player/playback_history.dart';
import 'package:zanzibarr/player/player_launcher.dart';
import 'package:zanzibarr/search/search_screen.dart';
import 'package:zanzibarr/settings/indexer_settings.dart';
import 'package:zanzibarr/settings/provider_settings.dart';
import 'package:zanzibarr/settings/settings_screen.dart';
import 'package:zanzibarr/src/rust/api/easynews.dart' show EasynewsConfigDto;
import 'package:zanzibarr/src/rust/api/search.dart';
import 'package:zanzibarr/update/update_service.dart';
import 'package:zanzibarr/tv_focus.dart';

import 'l10n_test_helper.dart';

/// TV kumandası (D-pad) gezinti testleri.
///
/// Android TV'de DPAD_UP/DOWN/LEFT/RIGHT LogicalKeyboardKey.arrow* olarak,
/// DPAD_CENTER LogicalKeyboardKey.select olarak gelir (Flutter Android
/// embedding eşlemesi). Bu testler gerçek tuş olayları göndererek ekranların
/// kumandayla uçtan uca gezilebildiğini kanıtlar.

class _FakeProviderStore extends ProviderSettingsStore {
  ProviderSettings saved = const ProviderSettings(
    host: 'news.example.com',
    username: 'kullanici',
    password: 'TESTPASS123',
  );
  List<ProviderProfile> profiles = const [
    ProviderProfile(
      id: 'default',
      host: 'news.example.com',
      username: 'kullanici',
      password: 'TESTPASS123',
    ),
  ];
  String? activeId = 'default';

  // Ayarlar ekranı artık profil API'siyle okur; gezinti testleri dolu
  // biçim alanlarıyla çalışır (hesaplar gerçek veriyle açılır).
  @override
  Future<List<ProviderProfile>> loadProfiles() async => profiles;

  @override
  Future<String?> activeProfileId() async => activeId;

  @override
  Future<void> saveProfile(ProviderProfile profile) async {
    final index = profiles.indexWhere((p) => p.id == profile.id);
    final updated = profiles.toList();
    if (index >= 0) {
      updated[index] = profile;
    } else {
      updated.add(profile);
    }
    profiles = updated;
    activeId = profile.id;
    saved = profile.settings;
  }

  @override
  Future<void> deleteProfile(String id) async {
    profiles = profiles.where((p) => p.id != id).toList();
    if (activeId == id) {
      activeId = profiles.isEmpty ? null : profiles.first.id;
    }
  }

  @override
  Future<ProviderSettings> load() async => saved;
}

class _FakeIndexerStore extends IndexerSettingsStore {
  _FakeIndexerStore(this.settings);

  IndexerSettings settings;
  List<IndexerProfile> profiles = const [];

  /// Ayarlar ekranı ve arama ekranı profil API'siyle okur: tam yapılandırılmış
  /// ayarlar 'default' kimlikli tek profil olarak sunulur, boş ayarlar hiç
  /// profil vermez (aramaya katılmaz).
  @override
  Future<List<IndexerProfile>> loadProfiles() async {
    if (profiles.isNotEmpty) return profiles;
    if (!settings.isComplete) return const [];
    return [
      IndexerProfile(
        id: 'default',
        baseUrl: settings.baseUrl,
        apiKey: settings.apiKey,
      ),
    ];
  }

  @override
  Future<void> saveProfile(IndexerProfile profile) async {
    final index = profiles.indexWhere((p) => p.id == profile.id);
    final updated = profiles.toList();
    if (index >= 0) {
      updated[index] = profile;
    } else {
      updated.add(profile);
    }
    profiles = updated;
    settings = profile.settings;
  }

  @override
  Future<void> deleteProfile(String id) async {
    profiles = profiles.where((p) => p.id != id).toList();
  }

  @override
  Future<IndexerSettings> load() async => settings;
}

class _NullUpdateService extends UpdateService {
  @override
  Future<ReleaseInfo?> checkForUpdate() async => null;
}

class _MemoryPreferenceStorage implements PlayerPreferenceStorage {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

/// Birincil odağın verilen bulucunun alt ağacında olup olmadığı.
/// (Odaktaki Focus öğesi, kartın metninin *atasıdır*; hedefin atalarında
/// odak öğesini ararız.)
bool _focusedWithin(Finder finder) {
  final focusContext = FocusManager.instance.primaryFocus?.context;
  if (focusContext == null) return false;
  final targets = finder.evaluate();
  if (targets.isEmpty) return false;
  Element? current = targets.first;
  while (current != null) {
    if (current == focusContext) return true;
    Element? parent;
    current.visitAncestorElements((element) {
      parent = element;
      return false;
    });
    current = parent;
  }
  return false;
}

/// Odaktaki widget'ı okunabilir bir etikete çevirir (gezinti sırasını
/// doğrulamak için). Liste kaydığında oluşturulan widget'lar değiştiği için
/// metin alanları içerikleriyle, düğmeler etiketleriyle tanımlanır.
/// Türkçe etiketler l10nTestApp ile uyumludur.
String _focusLabel(WidgetTester tester) {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return 'HİÇBİRŞEY';
  W? ancestor<W extends Widget>() => context.findAncestorWidgetOfExactType<W>();
  if (ancestor<DropdownButtonFormField<Locale>>() != null) return 'dil-seçici';
  if (ancestor<SegmentedButton<ThemeMode>>() != null) return 'tema';
  final textForm = ancestor<TextFormField>();
  if (textForm != null) return 'alan:${textForm.controller?.text ?? ''}';
  if (ancestor<TextField>() != null) return 'arama-alanı';
  final iconButton = ancestor<IconButton>();
  if (iconButton != null) return 'simge:${iconButton.tooltip}';
  final outlined = ancestor<OutlinedButton>();
  if (outlined != null) return 'dışçizgili:${_buttonText(tester, outlined)}';
  final filled = ancestor<FilledButton>();
  if (filled != null) return 'dolgun:${_buttonText(tester, filled)}';
  if (ancestor<InkWell>() != null) return 'kart';
  return 'diğer:${context.widget.runtimeType}';
}

String _buttonText(WidgetTester tester, Widget button) {
  final texts = find.descendant(
    of: find.byWidget(button),
    matching: find.byType(Text),
  );
  return tester.widgetList<Text>(texts).map((text) => text.data).join('|');
}

Future<void> _dpadDown(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
  await tester.pumpAndSettle();
}

Future<void> _dpadUp(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
  await tester.pumpAndSettle();
}

// webOS/Tizen use web key events. Flutter's Android simulator map does not
// contain BrowserBack; the web map supports both TV Back aliases.
Future<void> _sendTvBackKey(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(
    key,
    platform: 'web',
    physicalKey: PhysicalKeyboardKey.escape,
  );
}

class _DeferredHistory extends PlaybackHistoryStore {
  _DeferredHistory() : super(storage: _MemoryPreferenceStorage());
  final reads = <Completer<List<PlaybackHistoryEntry>>>[];
  @override
  Future<List<PlaybackHistoryEntry>> load() {
    final c = Completer<List<PlaybackHistoryEntry>>();
    reads.add(c);
    return c.future;
  }
}

void main() {
  testWidgets('TV ignores history read from previously selected profile', (tester) async {
    tester.view.physicalSize = const Size(1920,1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final previous = PlayerLauncher.supportsFileSelection;
    PlayerLauncher.supportsFileSelection = false;
    addTearDown(() => PlayerLauncher.supportsFileSelection = previous);
    final store = _DeferredHistory();
    await tester.pumpWidget(l10nTestApp(HomeScreen(
      tvLayout:true, historyStore:store, updateService:_NullUpdateService(),
    )));
    expect(store.reads, hasLength(1));
    AccountService.changes.value++;
    await tester.pump();
    expect(store.reads, hasLength(2));
    store.reads.last.complete([const PlaybackHistoryEntry(
      nzbPath:'/tv/valeria.nzb', title:'Valeria Faro (2023) 1080p.mkv',
      positionSeconds:10, durationSeconds:600, updatedAtMs:2,
    )]);
    await tester.pumpAndSettle();
    store.reads.first.complete([const PlaybackHistoryEntry(
      nzbPath:'/tv/juan.nzb', title:'Juan Faro (2022) 1080p.mkv',
      positionSeconds:10, durationSeconds:600, updatedAtMs:1,
    )]);
    await tester.pumpAndSettle();
    expect(find.textContaining('Valeria Faro'), findsWidgets);
    expect(find.textContaining('Juan Faro'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('TV history refreshes after a local playback save', (tester) async {
    tester.view.physicalSize = const Size(1920,1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final previous = PlayerLauncher.supportsFileSelection;
    PlayerLauncher.supportsFileSelection = false;
    addTearDown(() => PlayerLauncher.supportsFileSelection = previous);
    final store = PlaybackHistoryStore(storage:_MemoryPreferenceStorage());
    await tester.pumpWidget(l10nTestApp(HomeScreen(
      tvLayout:true, historyStore:store, updateService:_NullUpdateService(),
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('Valeria Faro'), findsNothing);
    await store.save(const PlaybackHistoryEntry(
      nzbPath:'/tv/valeria.nzb', title:'Valeria Faro (2023) 1080p.mkv',
      positionSeconds:10, durationSeconds:600, updatedAtMs:2,
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Valeria Faro'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('TV Back returns through routes and OK activates focused controls',
      (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    var activated = false;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      builder: (_, child) =>
          TvRemoteNavigation(navigatorKey: navigator, child: child!),
      home: Scaffold(
        body: TextButton(
          autofocus: true,
          onPressed: () => activated = true,
          child: const Text('Home'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(activated, isTrue);
    navigator.currentState!.push<void>(MaterialPageRoute(
      builder: (_) => const Scaffold(body: Text('Catalog')),
    ));
    await tester.pumpAndSettle();
    navigator.currentState!.push<void>(MaterialPageRoute(
      builder: (_) => const Scaffold(body: Text('Details')),
    ));
    await tester.pumpAndSettle();
    await _sendTvBackKey(tester, LogicalKeyboardKey.browserBack);
    await tester.pumpAndSettle();
    expect(find.text('Details'), findsNothing);
    expect(find.text('Catalog'), findsOneWidget);
    await _sendTvBackKey(tester, LogicalKeyboardKey.goBack);
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(navigator.currentState!.canPop(), isFalse);
  });

  group('Ayarlar ekranı D-pad gezintisi', () {
    testWidgets(
      'açılışta odak dil seçicide başlar ve yukarı geri düğmesine çıkar',
      (tester) async {
        await tester.pumpWithL10n(
          SettingsScreen(
            store: _FakeProviderStore(),
            uiPreferences: turkishUiPreferences(),
            indexerStore: _FakeIndexerStore(const IndexerSettings()),
          ),
        );
        await tester.pumpAndSettle();

        expect(_focusLabel(tester), 'dil-seçici');

        await _dpadUp(tester);
        expect(_focusLabel(tester), startsWith('simge:'));
      },
    );

    testWidgets('aşağı ok tüm kontrolleri erişilebilir kılar', (tester) async {
      await tester.pumpWithL10n(
        SettingsScreen(
          store: _FakeProviderStore(),
          uiPreferences: turkishUiPreferences(),
          indexerStore: _FakeIndexerStore(const IndexerSettings()),
        ),
      );
      await tester.pumpAndSettle();

      final stops = <String>[_focusLabel(tester)];
      final steps = <String>[stops.first];
      // Hesap seçicileri, metadata alanları ve düğmeleri eklendi; zincir uzadı.
      for (var i = 0; i < 34; i++) {
        await _dpadDown(tester);
        final label = _focusLabel(tester);
        steps.add(label);
        if (label != stops.last) stops.add(label);
      }

      // Kusursuz gezinti ölçütü: her kontrol yön tuşlarıyla erişilebilir.
      // Yan yana alan çiftinde (port/bağlantı) aşağı ok birine iner; diğeri
      // yatay okla alınır ve ayrı testte sınanır.
      final expected = <String>{
        'dil-seçici',
        'tema',
        'alan:news.example.com',
        'alan:kullanici',
        'alan:TESTPASS123',
        'dolgun:Güvenle kaydet',
        'dışçizgili:Bağlantıyı sına',
        "dolgun:Indexer'ı kaydet",
        "dolgun:User-Agent'i kaydet",
        'dolgun:Metadata ayarlarını kaydet',
      };
      expect(
        stops.toSet(),
        containsAll(expected),
        reason: 'tüm kontroller D-pad ile erişilebilir olmalı: $stops',
      );
      // Yan yana alanlardan en az biri dikey gezintiyle alınmış olmalı.
      expect(
        stops.any((stop) => stop == 'alan:563' || stop == 'alan:10'),
        isTrue,
        reason: 'port/bağlantı sınırı çiftinden biri: $stops',
      );
      // Boş indexer alanları (URL + API anahtarı) VE boş OpenSubtitles
      // alanları (URL, anahtar, kullanıcı, parola) dolaşılmış olmalı.
      // Ardışık aynı etiketler stops'ta tekilleştiği için ham adımlarda
      // sayılır: zincir "alan: → alan:" diye iniyor.
      // Boş alan sayısı: hesap adı, indexer adı, indexer URL + anahtarı,
      // HTTP User-Agent, OpenSubtitles dörtlüsü ve metadata anahtar çifti (11).
      expect(
        steps.where((step) => step == 'alan:').length,
        11,
        reason: '$steps',
      );
    });

    testWidgets('yan yana alanlar arasında sol/sağ ok gezer', (tester) async {
      await tester.pumpWithL10n(
        SettingsScreen(
          store: _FakeProviderStore(),
          uiPreferences: turkishUiPreferences(),
          indexerStore: _FakeIndexerStore(const IndexerSettings()),
        ),
      );
      await tester.pumpAndSettle();

      // Sunucu adresi alanına in (dil → tema → sunucu). 2.5 adds two
      // switches (smart intro, saga progress) above it: allow 14 steps.
      for (
        var i = 0;
        i < 14 && _focusLabel(tester) != 'alan:news.example.com';
        i++
      ) {
        await _dpadDown(tester);
      }
      expect(_focusLabel(tester), 'alan:news.example.com');

      // Aşağı ok port/bağlantı çiftinden birine iner. Yatay çıkış imleç
      // kenarından yapılır: gezintiyle odaklanan alanda imleç sondadır, sol
      // ok önce imleci başa taşır, kenara varınca alandan çıkar.
      await _dpadDown(tester);
      final first = _focusLabel(tester);
      expect(
        first == 'alan:563' || first == 'alan:10',
        isTrue,
        reason: 'aşağı ok port veya bağlantı sınırına inmeli: $first',
      );
      final visited = <String>{first};
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        visited.add(_focusLabel(tester));
        if (visited.containsAll({'alan:563', 'alan:10'})) break;
      }
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        visited.add(_focusLabel(tester));
        if (visited.containsAll({'alan:563', 'alan:10'})) break;
      }
      expect(visited, containsAll({'alan:563', 'alan:10'}));
    });

    testWidgets('parola göz simgesi alandan sağ okla erişilebilir', (
      tester,
    ) async {
      await tester.pumpWithL10n(
        SettingsScreen(
          store: _FakeProviderStore(),
          uiPreferences: turkishUiPreferences(),
          indexerStore: _FakeIndexerStore(const IndexerSettings()),
        ),
      );
      await tester.pumpAndSettle();

      for (
        var i = 0;
        i < 26 && _focusLabel(tester) != 'alan:TESTPASS123';
        i++
      ) {
        await _dpadDown(tester);
      }
      expect(_focusLabel(tester), 'alan:TESTPASS123');

      // Göz simgesi alanın içindedir; imleç metin sonundayken sağ ok ona
      // geçer (klasik TV metin alanı deseni).
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(_focusLabel(tester), 'simge:Parolayı göster');

      // DPAD_CENTER gizliliği açar/kapatır; sol ok alana geri döner.
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(_focusLabel(tester), 'simge:Parolayı gizle');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(_focusLabel(tester), 'alan:TESTPASS123');
    });

    testWidgets(
      'DPAD_CENTER (select) odaktaki kaydet düğmesini etkinleştirir',
      (tester) async {
        final store = _FakeProviderStore();
        await tester.pumpWithL10n(
          SettingsScreen(
            store: store,
            uiPreferences: turkishUiPreferences(),
            indexerStore: _FakeIndexerStore(const IndexerSettings()),
          ),
        );
        await tester.pumpAndSettle();

        // "Güvenle kaydet" düğmesine inene kadar aşağı gez.
        for (
          var i = 0;
          i < 26 && _focusLabel(tester) != 'dolgun:Güvenle kaydet';
          i++
        ) {
          await _dpadDown(tester);
        }
        expect(_focusLabel(tester), 'dolgun:Güvenle kaydet');

        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();

        expect(find.text('Ayarlar güvenli depoya kaydedildi.'), findsOneWidget);
        expect(store.saved.host, 'news.example.com');
      },
    );
  });

  group('Arama ekranı D-pad gezintisi', () {
    Future<SearchPageDto> fakeSearch({
      List<IndexerConfigDto>? indexers,
      EasynewsConfigDto? easynews,
      required String query,
      required int limit,
      required int offset,
    }) async => SearchPageDto(
      total: BigInt.from(1),
      items: [
        SearchItemDto(
          title: 'Bir.Film.2024.2160p.WEB-DL.DV.HEVC-GRP',
          nzbUrl: 'https://indexer.example/getnzb/1',
          source: 'indexer',
          sourceId: 'default',
          sizeBytes: BigInt.from(1000000),
          badges: const ['2160p'],
          mediaKind: 'movie',
        ),
      ],
    );

    testWidgets(
      'odak arama alanında başlar, sonuç kartına inip select oynatır',
      (tester) async {
        String? downloadedUrl;
        await tester.pumpWithL10n(
          SearchScreen(
            store: _FakeIndexerStore(
              const IndexerSettings(
                baseUrl: 'https://indexer.example',
                apiKey: 'anahtar',
              ),
            ),
            searchFn: fakeSearch,
            downloadFn: (config, nzbUrl, suggestedName) async {
              downloadedUrl = nzbUrl;
              return '/tmp/indirilen.nzb';
            },
            onDownloaded: (_) {},
          ),
        );
        await tester.pumpAndSettle();

        expect(_focusLabel(tester), 'alan:');

        await tester.enterText(find.byType(TextField), 'film');
        // Klavyeden "ara" eylemi aramayı başlatır.
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(
          find.text('Bir.Film.2024.2160p.WEB-DL.DV.HEVC-GRP'),
          findsOneWidget,
        );

        // Sonuçlar gelince odak ilk karta taşınır (IME odağı düşürür; D-pad
        // zinciri karttan devam eder).
        expect(_focusLabel(tester), 'kart');

        // DPAD_CENTER kartı etkinleştirir → NZB indirme başlar.
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
        expect(downloadedUrl, 'https://indexer.example/getnzb/1');
      },
    );
  });

  group('Ana ekran D-pad gezintisi', () {
    testWidgets('ilk kart odaklı başlar, aşağı ok ikinci karta iner', (
      tester,
    ) async {
      await tester.pumpWidget(
        l10nTestApp(
          HomeScreen(
            historyStore: PlaybackHistoryStore(
              storage: _MemoryPreferenceStorage(),
            ),
            updateService: _NullUpdateService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        _focusedWithin(find.text('NZB seç ve oynat')),
        isTrue,
        reason: 'ilk odak NZB kartında olmalı',
      );

      await _dpadDown(tester);
      expect(_focusedWithin(find.text("Indexer'da ara")), isTrue);

      // İlk karttan yukarı çıkınca ayarlar dişlisine ulaşılmalı.
      await _dpadUp(tester);
      await _dpadUp(tester);
      expect(
        _focusedWithin(find.byIcon(Icons.settings_rounded)),
        isTrue,
        reason: 'yukarı ok ayarlar düğmesine çıkmalı',
      );
    });

    // Marea TV (LG webOS / Tizen): 1920×1080, sin selector de archivos.
    testWidgets(
      'Inicio TV: Catálogo enfocado, derecha busca, abajo sigue viendo, arriba ajustes',
      (tester) async {
        tester.view.physicalSize = const Size(1920, 1080);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final previous = PlayerLauncher.supportsFileSelection;
        PlayerLauncher.supportsFileSelection = false;
        addTearDown(() => PlayerLauncher.supportsFileSelection = previous);
        final storage = _MemoryPreferenceStorage();
        final store = PlaybackHistoryStore(storage: storage);
        await store.save(
          const PlaybackHistoryEntry(
            nzbPath: '/tv/faro.nzb',
            title: 'Faro norte (2022) 1080p.mkv',
            positionSeconds: 2400,
            durationSeconds: 6600,
            updatedAtMs: 1,
          ),
        );
        await tester.pumpWidget(
          l10nTestApp(
            HomeScreen(
              historyStore: store,
              updateService: _NullUpdateService(),
              tvLayout: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          _focusedWithin(find.byIcon(Icons.local_movies_rounded)),
          isTrue,
          reason: 'el primer foco es el Catálogo',
        );
        expect(find.byIcon(Icons.folder_open_rounded), findsNothing);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(
          _focusedWithin(find.byIcon(Icons.travel_explore_rounded)),
          isTrue,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        await _dpadDown(tester);
        expect(
          _focusedWithin(find.textContaining('Faro norte')),
          isTrue,
          reason: 'abajo llega a «Sigue la corriente»',
        );
        // Quitar vive debajo de la tarjeta: nunca se borra por accidente.
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);
        expect(_focusedWithin(find.byIcon(Icons.close_rounded)), isFalse);
        await _dpadDown(tester);
        expect(_focusedWithin(find.byIcon(Icons.close_rounded)), isTrue);
        await _dpadUp(tester);

        await _dpadUp(tester);
        await _dpadUp(tester);
        expect(
          _focusedWithin(find.byIcon(Icons.settings_rounded)),
          isTrue,
          reason: 'arriba llega a Ajustes',
        );
      },
    );
  });
}
