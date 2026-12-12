import 'package:engelsiz_kampus/app.dart';
import 'package:engelsiz_kampus/backend/help/help_escalation.dart';
import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/help/help_session.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/backend/models/obstacle_report.dart';
import 'package:engelsiz_kampus/core/data/campus_graph_provider.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/core/services/speech_recognizer.dart';
import 'package:engelsiz_kampus/core/widgets/app_bottom_nav.dart';
import 'package:engelsiz_kampus/core/widgets/demo_mode_banner.dart';
import 'package:engelsiz_kampus/core/widgets/simple_page.dart';
import 'package:engelsiz_kampus/features/destination/voice_match.dart';
import 'package:engelsiz_kampus/features/help/help_request_screen.dart';
import 'package:engelsiz_kampus/features/home/home_providers.dart';
import 'package:engelsiz_kampus/features/report/report_screen.dart';
import 'package:engelsiz_kampus/features/route_comparison/route_plan.dart';
import 'package:engelsiz_kampus/features/help/safety_call_button.dart';
import 'package:engelsiz_kampus/features/student/route_found_screen.dart';
import 'package:engelsiz_kampus/features/student/student_home_screen.dart';
import 'package:engelsiz_kampus/features/student/voice_destination_screen.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:engelsiz_kampus/models/campus_graph.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';
import '../helpers/semantics_helpers.dart';

/// Ana Giriş (n01) üzerinde, doğru konum.
const atMainGate = GeoPoint(39.90000, 32.86000);

/// Merkez Meydan (n03) ile Rampa Başı (n08) arasındaki e04'ün ortası.
const onE04 = GeoPoint(39.90115, 32.86065);

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(EngelsizKampusApp)));

CampusGraph graphOf(WidgetTester tester) =>
    containerOf(tester).read(campusGraphProvider).requireValue;

Future<void> tap(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

/// Demo modunda her ekranın en üstündeki etiket; ekran okuyucu önce onu,
/// sonra ekranın amacını okur.
const banner = DemoModeBanner.semanticsText;

void main() {
  group('Öğrenci ana ekranı', () {
    testWidgets('yalnızca durum satırı, beş büyük düğme ve Ayarlar', (
      tester,
    ) async {
      await pumpApp(tester);
      expect(find.byType(AppBottomNav), findsNothing);
      expect(find.byType(TextField), findsNothing);
      for (final banned in [
        'Son hedefler',
        'Sesli Dinle',
        'Ayrıntılar',
        'GPS Aktif',
        'GPS Kapalı',
      ]) {
        expect(find.text(banned), findsNothing, reason: banned);
      }
      expect(find.text('Engelsiz Kampüs · GPS kapalı · Demo'), findsOneWidget);
      expect(find.byType(BigButton), findsNWidgets(5));
      expect(find.text('Listeden Hedef Seç'), findsOneWidget);
      expect(find.text('Ayarlar'), findsOneWidget);
    });

    testWidgets('ekran okuyucu sırası: durum, beş düğme, en son Ayarlar', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(
        tester,
        location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
      );
      expect(readingOrder(tester), [
        banner,
        'Engelsiz Kampüs · GPS açık · Demo',
        StudentHomeLabels.where,
        StudentHomeLabels.pickFromList,
        StudentHomeLabels.whereAmI,
        StudentHomeLabels.help,
        StudentHomeLabels.report,
        StudentHomeLabels.settings,
      ]);
      // Beş büyük düğme + küçük "Ayarlar".
      expect(interactiveLabels(tester), hasLength(6));
      expect(smallTargets(tester), isEmpty);
      semantics.dispose();
    });

    testWidgets('beş düğme ekranı eşit böler, aralarında 12 dp; yazı en az '
        '24 sp ve kalın', (tester) async {
      await pumpApp(tester, size: const Size(400, 800));
      final rects = [
        for (final e in find.byType(BigButton).evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ];
      expect(rects, hasLength(5));
      for (final r in rects) {
        expect(r.height, closeTo(rects.first.height, 1));
        expect(r.width, closeTo(400 - 32, 1)); // tam genişlik (kenar 16)
        expect(r.height, greaterThan(800 / 5 - 70));
      }
      for (var i = 1; i < rects.length; i++) {
        expect(rects[i].top - rects[i - 1].bottom, closeTo(12, 0.5));
      }
      for (final label in [
        'Nereye gitmek istiyorsun?',
        'Listeden Hedef Seç',
        'Neredeyim?',
        'Yardım İste',
        'Engel Bildir',
      ]) {
        final text = tester.widget<Text>(find.text(label));
        expect(text.style!.fontSize, greaterThanOrEqualTo(24), reason: label);
        expect(text.style!.fontWeight, FontWeight.w800, reason: label);
      }
    });

    testWidgets('Neredeyim? beklemeden sesli söyler, sonucu düğmenin altında '
        'gösterir; ayrı ekran açmaz', (tester) async {
      final speech = FakeSpeechEngine();
      await pumpApp(
        tester,
        speech: speech,
        location: SimulatedLocationService(
          // Ana Giriş'in yaklaşık 22 m kuzeyi.
          initialFix: fixAt(const GeoPoint(39.90020, 32.86000)),
        ),
      );
      await tap(tester, 'Neredeyim?');
      expect(speech.spoken.last, contains('Ana Giriş'));
      expect(find.text('Ana Giriş yakını · 20 m'), findsOneWidget);
      // Hâlâ ana ekran.
      expect(find.text('Nereye gitmek istiyorsun?'), findsOneWidget);
    });

    testWidgets('ekran okuyucu açıkken duyuruyu ekran okuyucu yapar, uygulama '
        'sesi susar (ikisi aynı anda konuşmaz)', (tester) async {
      final speech = FakeSpeechEngine();
      final announcements = <String>[];
      await pumpApp(
        tester,
        speech: speech,
        screenReaderOn: true,
        announcements: announcements,
      );
      await tap(tester, 'Neredeyim?');
      expect(announcements.single, startsWith('Konum alınamadı.'));
      expect(speech.spoken, isEmpty);
    });

    for (final inAppScale in [1.0, 1.5]) {
      testWidgets('sistem yazısı 2x, uygulama ${inAppScale}x: taşma yok', (
        tester,
      ) async {
        await pumpApp(
          tester,
          size: const Size(320, 640),
          systemTextScale: 2,
          prefs: {'textScale': inAppScale},
        );
        await tap(tester, 'Neredeyim?');
        await scrollToEnd(tester);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Sesle hedef', () {
    testWidgets('önce "Gitmek istediğin yeri söyle" der, sonra dinler; '
        'tek yer bulunursa rota özeti ve iki büyük düğme', (tester) async {
      final semantics = tester.ensureSemantics();
      final speech = FakeSpeechEngine();
      final recognizer = FakeSpeechRecognizer([
        const Heard('kütüphaneye gitmek istiyorum'),
      ]);
      await pumpApp(
        tester,
        speech: speech,
        recognizer: recognizer,
        location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
      );
      await tap(tester, 'Nereye gitmek istiyorsun?');
      expect(speech.spoken.first, voicePrompt);
      expect(recognizer.listenCount, 1);

      final graph = graphOf(tester);
      final plan = RoutePlan.compute(graph, 'n01', 'n05', avoidStairs: false);
      final sentence = routeFoundSentence(graph.nodes['n05']!, plan);
      expect(
        sentence,
        matches(
          RegExp(
            r'^Kütüphane Girişi için erişilebilir rota bulundu\. \d+ metre, '
            r'(yaklaşık \d+ dakika|1 dakikadan az)\.',
          ),
        ),
      );
      expect(find.text(sentence), findsOneWidget);
      expect(speech.spoken.last, sentence);
      expect(find.text('Rotayı Başlat'), findsOneWidget);
      expect(find.text('Başka Yer Seç'), findsOneWidget);
      // Karşılaştırma tablosu yok.
      expect(find.text('En kısa rota'), findsNothing);
      expect(readingOrder(tester), [
        banner,
        sentence,
        'Rotayı başlat.',
        'Başka yer seç. Hedef listesini açar.',
        'Geri',
      ]);
      expect(interactiveLabels(tester), hasLength(3));
      semantics.dispose();
    });

    testWidgets('erişilebilir rota daha uzunsa farkı tek cümleyle söyler', (
      tester,
    ) async {
      await pumpApp(
        tester,
        recognizer: FakeSpeechRecognizer([const Heard('mühendislik')]),
        location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
      );
      await tap(tester, 'Nereye gitmek istiyorsun?');
      expect(
        find.text(
          'Mühendislik Fakültesi Girişi için erişilebilir rota bulundu. '
          '290 metre, yaklaşık 4 dakika. En kısa yoldan 110 metre uzun ama '
          'merdiven yok.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Rotayı Başlat erişilebilir rotayla navigasyonu açar', (
      tester,
    ) async {
      await pumpApp(
        tester,
        recognizer: FakeSpeechRecognizer([const Heard('mühendislik')]),
        location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
      );
      await tap(tester, 'Nereye gitmek istiyorsun?');
      await tap(tester, 'Rotayı Başlat');
      expect(find.text('Tekrar Dinle'), findsOneWidget);
      expect(
        containerOf(tester).read(targetVisitsProvider)['n04'],
        1,
        reason: 'en çok gidilen yerler sayacı',
      );
    });

    testWidgets('birden çok yer uyarsa en fazla 3 büyük seçenek', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(
        tester,
        recognizer: FakeSpeechRecognizer([
          const Heard('mühendislik ya da fen'),
        ]),
        location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
      );
      await tap(tester, 'Nereye gitmek istiyorsun?');
      expect(find.text('Hangisine gitmek istiyorsun?'), findsOneWidget);
      expect(find.text('Fen Fakültesi Girişi'), findsOneWidget);
      expect(find.text('Mühendislik Fakültesi Girişi'), findsOneWidget);
      expect(interactiveLabels(tester).length, lessThanOrEqualTo(5));
      await tap(tester, 'Fen Fakültesi Girişi');
      expect(
        find.textContaining('Fen Fakültesi Girişi için erişilebilir rota'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    for (final (name, result, spoken) in [
      ('mikrofon izni yoksa', const RecognizerUnavailable(), 'Mikrofon'),
      ('kullanıcı konuşmazsa', const NothingHeard(), 'Seni duyamadım'),
      ('yer bulunamazsa', const Heard('uzay istasyonu'), 'kayıtlı bir yer'),
    ]) {
      testWidgets('$name hedef listesine geçer', (tester) async {
        final speech = FakeSpeechEngine();
        await pumpApp(
          tester,
          speech: speech,
          recognizer: FakeSpeechRecognizer([result]),
        );
        await tap(tester, 'Nereye gitmek istiyorsun?');
        expect(find.text('Hedef adı yazarak ara'), findsOneWidget);
        expect(speech.spoken.last, contains(spoken));
        // Geri: ana ekran (ses ekranına dönülmez).
        await tap(tester, 'Geri');
        expect(find.text('Nereye gitmek istiyorsun?'), findsOneWidget);
      });
    }

    testWidgets('"Listeden Seç" konuşmadan listeye geçer', (tester) async {
      // Kullanıcı konuşana kadar dinleme sürer.
      final recognizer = FakeSpeechRecognizer.holding();
      await pumpApp(tester, recognizer: recognizer);
      await tap(tester, 'Nereye gitmek istiyorsun?');
      expect(find.text('Dinliyorum…'), findsOneWidget);
      await tap(tester, 'Listeden Seç');
      expect(find.text('Hedef adı yazarak ara'), findsOneWidget);
      expect(recognizer.cancelCount, greaterThan(0));
    });

    testWidgets('GPS yoksa başlangıç sorulur; listeden seçilince rota özeti', (
      tester,
    ) async {
      await pumpApp(
        tester,
        recognizer: FakeSpeechRecognizer([const Heard('yemekhane')]),
      );
      await tap(tester, 'Nereye gitmek istiyorsun?');
      expect(find.text('Başlangıç Noktasını Seç'), findsOneWidget);
      await tap(tester, 'Başlangıç Noktasını Seç');
      expect(
        find.text('Yemekhane Girişi: Nereden başlıyorsun?'),
        findsOneWidget,
      );
      await tap(tester, 'Ana Giriş');
      expect(
        find.textContaining('Yemekhane Girişi için erişilebilir rota'),
        findsOneWidget,
      );
    });
  });

  group('Sesli hedef eşleştirme', () {
    late CampusGraph graph;
    setUpAll(() async {
      graph = parseCampusGraph(demoGraphJson);
    });

    List<String> names(String spoken, [Map<String, int> visits = const {}]) => [
      for (final n in matchDestinations(graph, spoken, visits: visits)) n.name,
    ];

    test('Türkçe ekler ve büyük/küçük harf', () {
      expect(names('Kütüphaneye'), ['Kütüphane Girişi']);
      expect(names('spor salonuna gitmek istiyorum'), ['Spor Salonu Girişi']);
      expect(names('otobüs durağına'), ['Otobüs Durağı']);
      expect(names('YEMEKHANE'), ['Yemekhane Girişi']);
    });

    test('ünsüz yumuşaması (k -> ğ)', () {
      expect(names('mühendisliğe gitmek istiyorum'), [
        'Mühendislik Fakültesi Girişi',
      ]);
    });

    test('ayırt edici olmayan sözcük tek başına eşleşmez', () {
      expect(names('fakülte'), isEmpty);
      expect(names('giriş'), isEmpty);
      expect(names(''), isEmpty);
    });

    test('eşit eşleşmede en çok gidilen önce; en fazla 3', () {
      expect(names('mühendislik ya da fen', {'n10': 3, 'n04': 1}), [
        'Fen Fakültesi Girişi',
        'Mühendislik Fakültesi Girişi',
      ]);
      expect(
        matchDestinations(graph, 'kütüphane yemekhane spor otobüs').length,
        maxVoiceChoices,
      );
    });
  });

  group('Hedef listesi (öğrenci)', () {
    testWidgets('en çok gidilen 5 yer en üstte; seçince rota özeti', (
      tester,
    ) async {
      await pumpApp(
        tester,
        size: const Size(400, 2400),
        location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
        prefs: {
          'targetVisits': [
            'n05=9',
            'n04=7',
            'n06=5',
            'n07=3',
            'n10=2',
            'n11=1',
            'n99=50', // artık haritada yok
          ],
        },
      );
      await goTo(tester, AppRoutes.pickTarget);
      expect(find.text('En çok gidilen yerler'), findsOneWidget);
      final header = tester.getTopLeft(find.text('En çok gidilen yerler')).dy;
      final next = tester.getTopLeft(find.text('Bina girişleri')).dy;
      final popular = [
        for (final id in ['n05', 'n04', 'n06', 'n07', 'n10'])
          graphOf(tester).nodes[id]!.name,
      ];
      var previous = header;
      for (final name in popular) {
        final y = tester.getTopLeft(find.text(name)).dy;
        expect(y, inExclusiveRange(previous, next), reason: name);
        previous = y;
      }
      // 6. sıradaki (Spor Salonu) normal listede.
      expect(
        tester.getTopLeft(find.text('Spor Salonu Girişi')).dy,
        greaterThan(next),
      );
      await tap(tester, 'Kütüphane Girişi');
      expect(
        find.textContaining('Kütüphane Girişi için erişilebilir rota'),
        findsOneWidget,
      );
    });
  });

  group('Aktif navigasyon (öğrenci)', () {
    Future<FakeScreenAwake> startNavigation(
      WidgetTester tester, {
      FakeSpeechEngine? speech,
      Size size = const Size(400, 800),
    }) async {
      final awake = FakeScreenAwake();
      await pumpApp(
        tester,
        size: size,
        speech: speech,
        screenAwake: awake,
        location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
      );
      await goTo(tester, AppRoutes.navigate('n01', 'n04', 'erisilebilir'));
      return awake;
    }

    testWidgets('üst 2/3 dev "Tekrar Dinle", altta Neredeyim? ve Yardım İste, '
        'en altta Rotayı Bitir; ek öğe yok', (tester) async {
      final semantics = tester.ensureSemantics();
      await startNavigation(tester);
      for (final banned in [
        'Duraklat',
        'Kalan mesafe',
        'GPS doğruluğu',
        'Sıradaki',
      ]) {
        expect(find.textContaining(banned), findsNothing, reason: banned);
      }
      expect(find.byType(LinearProgressIndicator), findsNothing);
      final repeat = tester.getRect(
        find.ancestor(
          of: find.text('Tekrar Dinle'),
          matching: find.byType(InkWell),
        ),
      );
      final end = tester.getRect(
        find.ancestor(
          of: find.text('Rotayı Bitir'),
          matching: find.byType(BigButton),
        ),
      );
      // Geri ve başlıktan sonra kalan alanın ~2/3'ü.
      final usable = end.bottom - repeat.top;
      expect(repeat.height / usable, greaterThan(0.5));
      final order = readingOrder(tester);
      expect(order.first, banner);
      expect(order[1], 'Navigasyon');
      expect(order[2], startsWith('Tekrar dinle. Mevcut talimat: '));
      expect(order[2], matches(RegExp(r'Hedefe \d+ metre kaldı\.$')));
      expect(order.sublist(3), [
        'Neredeyim? Konumunu sesli duy.',
        'Yardım iste. Rota devam ederken gönüllüden yardım iste.',
        'Rotayı bitir. Önce onay sorulur.',
        'Geri',
      ]);
      expect(interactiveLabels(tester), hasLength(5));
      expect(smallTargets(tester), isEmpty);
      semantics.dispose();
    });

    testWidgets('Tekrar Dinle talimatı kalan mesafeyle okur', (tester) async {
      final speech = FakeSpeechEngine();
      await startNavigation(tester, speech: speech);
      await tester.tap(find.text('Tekrar Dinle'));
      await tester.pumpAndSettle();
      expect(
        speech.spoken,
        contains(
          matches(RegExp(r'^Ana Giriş noktasından.*Hedefe \d+ metre kaldı\.$')),
        ),
      );
    });

    testWidgets('Neredeyim? sesli söyler, Yardım İste yardım akışını açar', (
      tester,
    ) async {
      final speech = FakeSpeechEngine();
      await startNavigation(tester, speech: speech);
      await tap(tester, 'Neredeyim?');
      expect(speech.spoken.last, contains('Ana Giriş'));
      await signInDemoStudent(tester);
      await tap(tester, 'Yardım İste');
      expect(find.text('Ne tür yardım istiyorsun?'), findsOneWidget);
      // Geri: navigasyon sürüyor.
      await tap(tester, 'Geri');
      expect(find.text('Tekrar Dinle'), findsOneWidget);
    });

    testWidgets('Rotayı Bitir iki büyük düğmeyle sorar; Hayır sürdürür, Evet '
        'bitirir; ekran navigasyonda açık kalır', (tester) async {
      final awake = await startNavigation(tester);
      expect(awake.isOn, isTrue);
      await tap(tester, 'Rotayı Bitir');
      expect(find.text('Rotayı bitirmek istiyor musun?'), findsOneWidget);
      expect(find.text('Evet, bitir'), findsOneWidget);
      expect(find.text('Hayır, devam et'), findsOneWidget);
      await tap(tester, 'Hayır, devam et');
      expect(find.text('Tekrar Dinle'), findsOneWidget);

      // Geri düğmesi de önce sorar.
      await tap(tester, 'Geri');
      expect(find.text('Rotayı bitirmek istiyor musun?'), findsOneWidget);
      await tap(tester, 'Evet, bitir');
      expect(find.text('Tekrar Dinle'), findsNothing);
      expect(awake.isOn, isFalse);
    });

    for (final inAppScale in [1.0, 1.5]) {
      testWidgets('sistem yazısı 2x, uygulama ${inAppScale}x: taşma yok', (
        tester,
      ) async {
        await pumpApp(
          tester,
          size: const Size(320, 640),
          systemTextScale: 2,
          prefs: {'textScale': inAppScale},
          location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
        );
        await goTo(tester, AppRoutes.navigate('n01', 'n04', 'erisilebilir'));
        await scrollToEnd(tester);
        expect(tester.takeException(), isNull);
        await tap(tester, 'Rotayı Bitir');
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Yardım İste (öğrenci)', () {
    testWidgets('1. adım: dört büyük düğme; 2. adım: konum onayı; 3. adım: '
        'durum sesli okunur ve değişince bildirilir', (tester) async {
      final semantics = tester.ensureSemantics();
      final speech = FakeSpeechEngine();
      await pumpApp(
        tester,
        speech: speech,
        location: SimulatedLocationService(initialFix: fixAt(onE04)),
      );
      await signInDemoStudent(tester);
      await tap(tester, 'Yardım İste');
      expect(readingOrder(tester), [
        banner,
        'Ne tür yardım istiyorsun?',
        'Kayboldum',
        'Engelle karşılaştım',
        'Bina girişini bulamıyorum',
        'Bana eşlik edilsin',
        'Geri',
        SafetyCallTexts.demoSemantics,
      ]);
      expect(interactiveLabels(tester), hasLength(6));

      await tap(tester, 'Kayboldum');
      final local = containerOf(tester).read(localBackendProvider);
      expect(find.text(helpConsentQuestion), findsOneWidget);
      expect(readingOrder(tester), [
        banner,
        helpConsentQuestion,
        'Yardım türü: Kayboldum. Demo: talep simüle edilir, kimseye gitmez.',
        'Evet, yardım iste',
        'Vazgeç',
        'Geri',
        SafetyCallTexts.demoSemantics,
      ]);
      expect(local.helpRequests.values, isEmpty);

      await tap(tester, 'Evet, yardım iste');
      final request = local.helpRequests.values.single;
      expect(request.type, HelpType.lost);
      // Kademeli destek: önce yakındaki gönüllülere sorulur.
      expect(request.stage, HelpStage.nearby);
      expect(
        speech.spoken.last,
        helpStageAnnouncement(HelpStage.nearby, demo: true),
      );
      expect(
        find.text(helpStatusMessage(HelpStatus.open, demo: true)),
        findsOneWidget,
      );
      expect(find.text('Talebi İptal Et'), findsOneWidget);
      expect(find.text(SafetyCallTexts.label), findsOneWidget);

      // Talebin sorulduğu gönüllülerden biri (kendi konumundan süre
      // hesaplayarak) kabul eder.
      await containerOf(tester)
          .read(helpServiceProvider)
          .accept(
            request.id,
            request.targetUids.first,
            volunteerName: 'Ayşe',
            etaMinutes: 3,
          );
      await tester.pumpAndSettle();
      // Demo modu: ad ve süre okunur ama "Demo:" ön eki ve simülasyon
      // notuyla.
      const accepted =
          'Demo: Ayşe yardım talebini kabul etti, yaklaşık 3 dakikada '
          'yanında. Bu bir simülasyon; gerçekte kimse gelmiyor.';
      expect(speech.spoken.last, accepted);
      expect(find.text(accepted), findsOneWidget);
      expect(local.helpLocations[request.id], isNotNull);

      await tap(tester, 'Talebi İptal Et');
      expect(
        speech.spoken.last,
        helpStatusMessage(HelpStatus.cancelled, demo: true),
      );
      expect(local.helpLocations[request.id], isNull);
      await tap(tester, 'Ana Ekrana Dön');
      expect(find.text('Nereye gitmek istiyorsun?'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('Vazgeç hiçbir şey göndermez, ana ekrana döner', (
      tester,
    ) async {
      await pumpApp(tester);
      await signInDemoStudent(tester);
      await tap(tester, 'Yardım İste');
      await tap(tester, 'Bana eşlik edilsin');
      await tap(tester, 'Vazgeç');
      expect(
        containerOf(tester).read(localBackendProvider).helpRequests.values,
        isEmpty,
      );
      expect(find.text('Nereye gitmek istiyorsun?'), findsOneWidget);
    });

    testWidgets('ekran okuyucu açıkken durum değişikliğini ekran okuyucu '
        'duyurur, uygulama sesi susar', (tester) async {
      final speech = FakeSpeechEngine();
      final announcements = <String>[];
      await pumpApp(
        tester,
        speech: speech,
        screenReaderOn: true,
        announcements: announcements,
      );
      await signInDemoStudent(tester);
      await tap(tester, 'Yardım İste');
      await tap(tester, 'Engelle karşılaştım');
      await tap(tester, 'Evet, yardım iste');
      expect(
        announcements.last,
        helpStageAnnouncement(HelpStage.nearby, demo: true),
      );
      expect(speech.spoken, isEmpty);
    });
  });

  group('Engel Bildir (öğrenci)', () {
    testWidgets('tek sütunda altı kategori; onay; gönderince sesli onay', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final speech = FakeSpeechEngine();
      await pumpApp(
        tester,
        speech: speech,
        size: const Size(400, 1000),
        location: SimulatedLocationService(initialFix: fixAt(onE04)),
      );
      await tap(tester, 'Engel Bildir');
      const labels = [
        'Yol kapalı',
        'Kazı/inşaat',
        'Yolda araç',
        'Kaldırım bozuk',
        'Hissedilebilir yüzey kapalı',
        'Diğer',
      ];
      expect(readingOrder(tester), [
        banner,
        'Hangi engelle karşılaştın?',
        ...labels,
        'Geri',
      ]);
      // Tek sütun: hepsi aynı x ve genişlikte, alt alta.
      final rects = [
        for (final l in labels)
          tester.getRect(
            find.ancestor(of: find.text(l), matching: find.byType(BigButton)),
          ),
      ];
      for (var i = 1; i < rects.length; i++) {
        expect(rects[i].left, rects.first.left);
        expect(rects[i].width, rects.first.width);
        expect(rects[i].top, greaterThan(rects[i - 1].bottom));
      }
      expect(smallTargets(tester), isEmpty);

      await tap(tester, 'Kazı/inşaat');
      expect(
        find.text('Engel bulunduğun konuma bildirilecek. Gönderilsin mi?'),
        findsOneWidget,
      );
      expect(interactiveLabels(tester), [
        'Evet, gönder',
        'Açıklama ekle. İsteğe bağlı; yazmadan da gönderebilirsin.',
        'Vazgeç',
        'Geri',
      ]);
      await tap(tester, 'Evet, gönder');
      expect(speech.spoken.last, reportDemoMessage);
      expect(find.text(reportDemoMessage), findsOneWidget);
      final saved = containerOf(tester)
          .read(localBackendProvider)
          .reports
          .values
          .single;
      expect(saved.category, ReportCategory.excavation);
      expect(saved.status, ReportStatus.pending);
      expect(saved.edgeId, 'e04');
      expect(saved.description, isNull);
      semantics.dispose();
    });

    testWidgets('açıklama isteğe bağlı, ayrı düğmede', (tester) async {
      await pumpApp(
        tester,
        location: SimulatedLocationService(initialFix: fixAt(onE04)),
      );
      await tap(tester, 'Engel Bildir');
      await tap(tester, 'Yolda araç');
      await tap(tester, 'Açıklama ekle');
      await tester.enterText(find.byType(TextField), 'Rampa önünde araç');
      await tap(tester, 'Tamam');
      expect(
        find.textContaining('Açıklama: Rampa önünde araç.'),
        findsOneWidget,
      );
      await tap(tester, 'Evet, gönder');
      expect(
        containerOf(tester)
            .read(localBackendProvider)
            .reports
            .values
            .single
            .description,
        'Rampa önünde araç',
      );
    });

    testWidgets('konum yoksa bunu söyler; Vazgeç hiçbir şey kaydetmez', (
      tester,
    ) async {
      await pumpApp(tester);
      await tap(tester, 'Engel Bildir');
      await tap(tester, 'Diğer');
      expect(
        find.text(
          'Konumun alınamadı; engel konumsuz bildirilecek. Gönderilsin mi?',
        ),
        findsOneWidget,
      );
      await tap(tester, 'Vazgeç');
      expect(
        containerOf(tester).read(localBackendProvider).reports.values,
        isEmpty,
      );
    });

    testWidgets('internet yoksa GÖNDERİLMEDİĞİ sesli söylenir', (tester) async {
      final speech = FakeSpeechEngine();
      await pumpApp(tester, speech: speech);
      containerOf(tester).read(demoOfflineProvider.notifier).set(true);
      await tap(tester, 'Engel Bildir');
      await tap(tester, 'Yol kapalı');
      await tap(tester, 'Evet, gönder');
      expect(speech.spoken.last, reportQueuedMessage);
    });
  });

  group('Ayarlar (öğrenci)', () {
    testWidgets('dört büyük düğme; Diğer Ayarlar\'dan gönüllü girişi sekmeli '
        'arayüze geçirir', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, size: const Size(400, 2000));
      await tap(tester, 'Ayarlar');
      expect(interactiveLabels(tester), hasLength(5));
      await tap(tester, 'Diğer Ayarlar');
      await tester.scrollUntilVisible(find.text('Hakkında ve lisanslar'), 200);
      expect(find.text('Hakkında ve lisanslar'), findsOneWidget);
      await tap(tester, 'Demo rolü seç (gönüllü / yönetici)');
      await tap(tester, 'Gönüllü');
      expect(find.byType(AppBottomNav), findsOneWidget);
      semantics.dispose();
    });
  });

  group('Tüm öğrenci ekranları', () {
    final screens = <String, Future<void> Function(WidgetTester)>{
      'ana ekran': (t) async {},
      'sesle hedef (seçenekler)': (t) => tap(t, 'Nereye gitmek istiyorsun?'),
      'rota bulundu': (t) => goTo(t, AppRoutes.routeFoundFor('n04')),
      'hedef listesi': (t) => goTo(t, AppRoutes.pickTarget),
      'navigasyon': (t) =>
          goTo(t, AppRoutes.navigate('n01', 'n04', 'erisilebilir')),
      'yardım 1. adım': (t) async {
        await signInDemoStudent(t);
        await tap(t, 'Yardım İste');
      },
      'yardım 2. adım': (t) async {
        await signInDemoStudent(t);
        await tap(t, 'Yardım İste');
        await tap(t, 'Kayboldum');
      },
      'yardım 3. adım': (t) async {
        await signInDemoStudent(t);
        await tap(t, 'Yardım İste');
        await tap(t, 'Kayboldum');
        await tap(t, 'Evet, yardım iste');
      },
      'engel bildir': (t) => tap(t, 'Engel Bildir'),
      'engel onayı': (t) async {
        await tap(t, 'Engel Bildir');
        await tap(t, 'Yol kapalı');
      },
      'ayarlar': (t) => tap(t, 'Ayarlar'),
    };

    Future<void> open(
      WidgetTester tester,
      String name, {
      Size size = const Size(400, 900),
      double systemTextScale = 1,
      Map<String, Object> prefs = const {},
    }) async {
      // Aynı testte uygulama yeniden açılırken önceki durum kalmasın.
      await tester.pumpWidget(const SizedBox());
      await pumpApp(
        tester,
        size: size,
        systemTextScale: systemTextScale,
        prefs: prefs,
        recognizer: FakeSpeechRecognizer([
          const Heard('mühendislik ya da fen'),
        ]),
        location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
      );
      await screens[name]!(tester);
    }

    for (final name in screens.keys) {
      testWidgets('$name: amaç önce okunur, Geri en son; dokunma alanları '
          '64 dp', (tester) async {
        final semantics = tester.ensureSemantics();
        // Test yazı tipinde her harf 1 em genişliğinde: "Nereye gitmek
        // istiyorsun?" gerçekteki 2 satır yerine 4 satır olur ve beş düğme
        // 900 dp'ye sığmaz (son düğme kaydırılınca görünür). Gerçek yazı
        // tipiyle 360x760'ta sığdığı ekran görüntüsünde doğrulanıyor.
        await open(
          tester,
          name,
          size: name == 'ana ekran'
              ? const Size(400, 1100)
              : const Size(400, 900),
        );
        final order = readingOrder(tester);
        expect(order.first, banner);
        if (name.startsWith('yardım')) {
          // Yardım ekranlarında altta sabit "Güvenliği Ara": kaydırılan
          // alandan (amaç, içerik, Geri) sonra okunur.
          expect(order.last, SafetyCallTexts.demoSemantics);
          expect(order[order.length - 2], 'Geri', reason: order.join(' | '));
        } else if (name != 'ana ekran') {
          expect(order.last, 'Geri', reason: order.join(' | '));
        }
        expect(smallTargets(tester), isEmpty);
        if (name == 'ana ekran') {
          // En fazla 5 ana öğe: beş büyük düğme (+ küçük "Ayarlar").
          expect(find.byType(BigButton), findsNWidgets(5));
        } else if (name != 'engel bildir' && name != 'hedef listesi') {
          // Sabit "Güvenliği Ara" ana öğe sayılmaz.
          final labels = interactiveLabels(tester)
              .where((l) => l != SafetyCallTexts.demoSemantics)
              .toList();
          expect(
            labels.length,
            lessThanOrEqualTo(5),
            reason: labels.join(' | '),
          );
        }
        semantics.dispose();
      });

      for (final inAppScale in [1.0, 1.5]) {
        testWidgets('$name: sistem yazısı 2x, uygulama ${inAppScale}x, taşma '
            'yok', (tester) async {
          await open(
            tester,
            name,
            size: const Size(320, 640),
            systemTextScale: 2,
            prefs: {'textScale': inAppScale},
          );
          await scrollToEnd(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final (highContrast, brightness) in [
      (false, Brightness.light),
      (false, Brightness.dark),
      (true, Brightness.light),
      (true, Brightness.dark),
    ]) {
      testWidgets('dokunma, etiket ve kontrast kuralları (yüksek kontrast: '
          '$highContrast, ${brightness.name})', (tester) async {
        final semantics = tester.ensureSemantics();
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        for (final name in screens.keys) {
          await open(
            tester,
            name,
            size: const Size(400, 1400),
            prefs: {'highContrast': highContrast},
          );
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
        semantics.dispose();
      });
    }
  });
}
