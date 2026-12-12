import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/features/settings/settings_screen.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

final simNavigation = AppRoutes.navigate('n01', 'n04', 'erisilebilir');
const simPrefs = {'simulationMode': true};

void main() {
  group('Aktif navigasyon (simülasyon)', () {
    testWidgets('talimat, sıradaki adım, mesafe ve büyük butonlar görünür', (
      tester,
    ) async {
      final speech = FakeSpeechEngine();
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        prefs: simPrefs,
        speech: speech,
        size: const Size(400, 2400),
      );
      await goTo(tester, simNavigation);

      expect(find.text('Navigasyon · Simülasyon'), findsOneWidget);
      expect(
        find.textContaining('Ana Giriş noktasından yola çıkın'),
        findsOneWidget,
      );
      expect(
        find.text('Sıradaki: Güvenlik Kavşağı: düz ilerleyin'),
        findsOneWidget,
      );
      expect(find.text('Kalan mesafe: 290 metre'), findsOneWidget);
      expect(find.text('GPS doğruluğu: bilinmiyor'), findsOneWidget);
      for (final label in [
        'Tekrar Dinle',
        'Neredeyim?',
        'Duraklat',
        'Rotayı Bitir',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Simülasyon kontrolleri'), findsOneWidget);
      expect(speech.spoken.first, startsWith('Ana Giriş noktasından'));
    });

    testWidgets('simülasyon adımları gerçek motoru ilerletir', (tester) async {
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        prefs: simPrefs,
        size: const Size(400, 2400),
      );
      await goTo(tester, simNavigation);

      await tester.tap(find.text('Sonraki düğüme atla'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Güvenlik Kavşağı noktasında düz ilerleyin'),
        findsOneWidget,
      );
      expect(find.text('GPS doğruluğu: ±5 metre (iyi)'), findsOneWidget);

      await tester.tap(find.text('GPS doğruluğunu düşür'));
      await tester.pumpAndSettle();
      expect(
        find.text('Konum doğruluğu düşük; talimatlar gecikebilir.'),
        findsOneWidget,
      );
      expect(find.text('GPS doğruluğu: ±35 metre (zayıf)'), findsOneWidget);
    });

    testWidgets('Tekrar Dinle son talimatı yeniden okur', (tester) async {
      final speech = FakeSpeechEngine();
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        prefs: simPrefs,
        speech: speech,
        size: const Size(400, 2400),
      );
      await goTo(tester, simNavigation);
      final first = speech.spoken.single;

      await tester.tap(find.text('Tekrar Dinle'));
      await tester.pumpAndSettle();
      expect(speech.spoken, [first, first]);
    });

    testWidgets('Duraklat / Devam', (tester) async {
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        prefs: simPrefs,
        size: const Size(400, 2400),
      );
      await goTo(tester, simNavigation);
      await tester.tap(find.text('Duraklat'));
      await tester.pumpAndSettle();
      expect(find.text('Devam'), findsOneWidget);
      expect(find.text('Navigasyon duraklatıldı.'), findsOneWidget);
      await tester.tap(find.text('Devam'));
      await tester.pumpAndSettle();
      expect(find.text('Duraklat'), findsOneWidget);
    });

    testWidgets('Rotayı Bitir onay ister; "Hayır" navigasyonu sürdürür', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        prefs: simPrefs,
        size: const Size(400, 2400),
      );
      await goTo(tester, simNavigation);

      await tester.tap(find.text('Rotayı Bitir'));
      await tester.pumpAndSettle();
      expect(find.text('Rota bitirilsin mi?'), findsOneWidget);
      await tester.tap(find.text('Hayır, devam et'));
      await tester.pumpAndSettle();
      expect(find.text('Navigasyon · Simülasyon'), findsOneWidget);

      await tester.tap(find.text('Rotayı Bitir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Evet, bitir'));
      await tester.pumpAndSettle();
      expect(find.text('Navigasyon · Simülasyon'), findsNothing);
      expect(find.text('Nereye gitmek istiyorsunuz?'), findsOneWidget);
    });

    testWidgets('Neredeyim? butonu en yakın noktayı gösterir ve okur', (
      tester,
    ) async {
      final speech = FakeSpeechEngine();
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        prefs: simPrefs,
        speech: speech,
        size: const Size(400, 2400),
      );
      await goTo(tester, simNavigation);
      await tester.tap(find.text('Simülasyonu başlat'));
      await tester.pump();
      await tester.tap(find.text('Neredeyim?'));
      await tester.pump();
      expect(
        find.textContaining('En yakın kayıtlı nokta Ana Giriş'),
        findsOneWidget,
      );
      expect(
        speech.spoken.last,
        startsWith('En yakın kayıtlı nokta Ana Giriş'),
      );
      await tester.tap(find.text('Simülasyonu duraklat'));
      await tester.pumpAndSettle();
    });
  });

  group('GPS yokken', () {
    testWidgets('izin verilmezse aktif navigasyon nedenini söyler', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        size: const Size(400, 1400),
      );
      await goTo(tester, simNavigation);
      expect(find.text('Aktif navigasyon başlatılamadı'), findsOneWidget);
      expect(find.textContaining('Konum izni verilmedi'), findsOneWidget);
    });

    testWidgets('başlangıç seçerken izin yoksa listeden seçilebilir', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        size: const Size(400, 1800),
      );
      await goTo(tester, AppRoutes.pickStartFor('n04'));
      await tester.tap(find.text('Konumumu başlangıç yap'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Konum izni verilmedi'), findsOneWidget);
      // Liste hâlâ kullanılabilir.
      await tester.tap(find.text('Ana Giriş'));
      await tester.pumpAndSettle();
      expect(find.text('En kısa rota'), findsOneWidget);
    });

    testWidgets('konum doğru ve yakınsa başlangıç otomatik seçilir', (
      tester,
    ) async {
      final location = SimulatedLocationService(
        initialFix: fixAt(const GeoPoint(39.90001, 32.86001)),
      );
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        location: location,
        size: const Size(400, 1800),
      );
      await goTo(tester, AppRoutes.pickStartFor('n04'));
      await tester.tap(find.text('Konumumu başlangıç yap'));
      await tester.pumpAndSettle();
      expect(find.text('Nereden: Ana Giriş'), findsOneWidget);
    });

    testWidgets('konum doğruluğu düşükse otomatik seçmez', (tester) async {
      final location = SimulatedLocationService(
        initialFix: fixAt(const GeoPoint(39.90001, 32.86001), accuracy: 45),
      );
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        location: location,
        size: const Size(400, 1800),
      );
      await goTo(tester, AppRoutes.pickStartFor('n04'));
      await tester.tap(find.text('Konumumu başlangıç yap'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Konumunuz kesin belirlenemiyor'),
        findsOneWidget,
      );
      expect(find.text('Nereden: Ana Giriş'), findsNothing);
    });
  });

  group('Neredeyim? ekranı', () {
    testWidgets('ana sayfadan açılır ve konumu sesli söyler', (tester) async {
      final speech = FakeSpeechEngine();
      final location = SimulatedLocationService(
        initialFix: fixAt(const GeoPoint(39.90001, 32.86001)),
      );
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        location: location,
        speech: speech,
        size: const Size(400, 1400),
      );
      // Ana sayfadaki "Neredeyim?" kartının "Ayrıntılar" butonu.
      await tester.tap(find.text('Ayrıntılar'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('En yakın kayıtlı nokta Ana Giriş'),
        findsOneWidget,
      );
      expect(speech.spoken.last, contains('Turnikelerin solunda'));
    });

    testWidgets('düşük doğrulukta kesin konuşmaz', (tester) async {
      final location = SimulatedLocationService(
        initialFix: fixAt(const GeoPoint(39.90001, 32.86001), accuracy: 60),
      );
      await pumpApp(tester, role: UserRole.volunteer, location: location);
      await goTo(tester, AppRoutes.whereAmI);
      expect(
        find.textContaining('Konumunuz kesin belirlenemiyor'),
        findsOneWidget,
      );
    });
  });

  testWidgets('ayarlarda güvenlik uyarısı ve simülasyon anahtarı var', (
    tester,
  ) async {
    final prefs = await pumpApp(
      tester,
      role: UserRole.volunteer,
      size: const Size(400, 2000),
    );
    await goTo(tester, AppRoutes.settings);
    expect(find.text(safetyNotice), findsOneWidget);
    expect(
      safetyNotice,
      'Bu uygulama beyaz baston veya refakatçinin yerine geçmez; GPS hatalı '
      'olabilir.',
    );
    await tester.tap(find.text('Simülasyon modu'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('simulationMode'), isTrue);
  });

  testWidgets('rota adımları ekranından navigasyon başlatılır', (tester) async {
    await pumpApp(
      tester,
      role: UserRole.volunteer,
      prefs: simPrefs,
      size: const Size(400, 1400),
    );
    await goTo(tester, AppRoutes.routeSteps('n01', 'n04', 'erisilebilir'));
    await tester.tap(find.text('Sesli navigasyonu başlat'));
    await tester.pumpAndSettle();
    expect(find.text('Navigasyon · Simülasyon'), findsOneWidget);
  });

  group('Büyük yazı ve erişilebilirlik', () {
    for (final (name, location, prefs) in [
      ('navigasyon', simNavigation, simPrefs),
      ('navigasyon - GPS yok', simNavigation, const <String, Object>{}),
      ('neredeyim', AppRoutes.whereAmI, const <String, Object>{}),
    ]) {
      testWidgets('$name: sistem yazısı 2x, uygulama yazısı 1.5x, taşma yok', (
        tester,
      ) async {
        await pumpApp(
          tester,
          role: UserRole.volunteer,
          size: const Size(320, 640),
          systemTextScale: 2.0,
          prefs: {...prefs, 'textScale': 1.5},
        );
        await goTo(tester, location);
        await scrollToEnd(tester);
        expect(tester.takeException(), isNull);
      });

      for (final highContrast in [false, true]) {
        testWidgets('$name: dokunma alanı, etiket ve kontrast '
            '(yüksek kontrast: $highContrast)', (tester) async {
          final semantics = tester.ensureSemantics();
          await pumpApp(
            tester,
            role: UserRole.volunteer,
            size: const Size(400, 2600),
            prefs: {...prefs, 'highContrast': highContrast},
          );
          await goTo(tester, location);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          semantics.dispose();
        });
      }
    }
  });
}
