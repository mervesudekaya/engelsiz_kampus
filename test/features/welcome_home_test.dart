import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/features/student/student_home_screen.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

void main() {
  const firstLaunch = {'onboardingDone': false};

  group('Açılış ekranı', () {
    testWidgets('ilk açılışta görünür; istenmeyen öğeler yok', (tester) async {
      await pumpApp(tester, prefs: firstLaunch);
      expect(find.text('Engelsiz Kampüs'), findsOneWidget);
      expect(
        find.text('Kastamonu Üniversitesi Kuzeykent Kampüsü'),
        findsOneWidget,
      );
      expect(find.text('Hemen Başla'), findsOneWidget);
      expect(find.text('Gönüllü Girişi'), findsOneWidget);
      expect(find.text('Yönetici Girişi'), findsOneWidget);
      for (final banned in [
        'Eğitimci',
        'Sesle',
        'web paneli',
        'Erişilebilirlik yardımcısı',
      ]) {
        expect(find.textContaining(banned, findRichText: true), findsNothing);
      }
      expect(find.byType(Switch), findsNothing);
      // Ana sayfa henüz açılmadı.
      expect(find.text('Nereye gitmek istiyorsunuz?'), findsNothing);
    });

    testWidgets('Hemen Başla ana sayfaya geçer ve bir daha gösterilmez', (
      tester,
    ) async {
      final prefs = await pumpApp(tester, prefs: firstLaunch);
      await tester.tap(find.text('Hemen Başla'));
      await tester.pumpAndSettle();
      // Öğrencinin sade ana ekranı.
      expect(find.text('Nereye gitmek istiyorsun?'), findsOneWidget);
      expect(prefs.getBool('onboardingDone'), isTrue);

      // İkinci açılış: kayıtlı tercihle doğrudan ana sayfa.
      await pumpApp(tester, prefs: {'onboardingDone': true});
      expect(find.text('Hemen Başla'), findsNothing);
      expect(find.text('Nereye gitmek istiyorsun?'), findsOneWidget);
    });

    testWidgets('Gönüllü Girişi (demo) gönüllü rolüyle ana sayfaya geçer', (
      tester,
    ) async {
      await pumpApp(tester, prefs: firstLaunch, size: const Size(400, 1400));
      await tester.tap(find.text('Gönüllü Girişi'));
      await tester.pumpAndSettle();
      expect(find.text('Gönüllü Girişi'), findsOneWidget); // başlık
      await tester.tap(find.text('Demo: Gönüllü olarak devam et'));
      await tester.pumpAndSettle();
      expect(find.text('Nereye gitmek istiyorsunuz?'), findsOneWidget);
      await tapTab(tester, 'Profil');
      expect(find.text('Gönüllü'), findsOneWidget); // rol
      expect(find.text('Gönüllü paneli'), findsOneWidget);
      expect(find.text('Yönetici paneli'), findsNothing);
    });

    testWidgets('Yönetici Girişi (demo) yönetici rolüyle ana sayfaya geçer', (
      tester,
    ) async {
      await pumpApp(tester, prefs: firstLaunch, size: const Size(400, 1600));
      await tester.tap(find.text('Yönetici Girişi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Demo: Yönetici olarak devam et'));
      await tester.pumpAndSettle();
      expect(find.text('Nereye gitmek istiyorsunuz?'), findsOneWidget);
      await tapTab(tester, 'Profil');
      expect(find.text('Yönetici paneli'), findsOneWidget);
    });

    testWidgets('geri tuşu giriş ekranından açılış ekranına döner', (
      tester,
    ) async {
      await pumpApp(tester, prefs: firstLaunch);
      await tester.tap(find.text('Yönetici Girişi'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Hemen Başla'), findsOneWidget);
    });
  });

  // Sekmeli ana sayfa (gönüllü / yönetici). Öğrencinin "Neredeyim?" düğmesi
  // student_screens_test.dart'ta.
  group('Ana sayfa konumu (gönüllü)', () {
    testWidgets('izin yoksa "GPS Kapalı" ve "Konum alınamadı"', (tester) async {
      await pumpApp(tester, role: UserRole.volunteer);
      expect(find.text('GPS Kapalı'), findsOneWidget);
      expect(find.text('Konum alınamadı'), findsOneWidget);
    });

    testWidgets('konum varsa en yakın nokta ve uzaklık gerçek veriden gelir', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        location: SimulatedLocationService(
          // Ana Giriş'in yaklaşık 22 m kuzeyi.
          initialFix: fixAt(const GeoPoint(39.90020, 32.86000)),
        ),
      );
      expect(find.text('GPS Aktif'), findsOneWidget);
      expect(find.text('Ana Giriş yakını · 20 m'), findsOneWidget);
    });

    testWidgets('düşük doğrulukta kesin uzaklık söylenmez', (tester) async {
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        location: SimulatedLocationService(
          initialFix: fixAt(const GeoPoint(39.90001, 32.86001), accuracy: 60),
        ),
      );
      expect(
        find.text('Konum kesin değil · en yakın: Ana Giriş'),
        findsOneWidget,
      );
    });

    testWidgets('konum servisi açık ama konum gelmezse "Konum alınamadı"', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        location: SimulatedLocationService(),
      );
      expect(find.text('GPS Aktif'), findsOneWidget);
      expect(find.text('Konum alınamadı'), findsOneWidget);
    });

    testWidgets('Sesli Dinle konumu sesli okur', (tester) async {
      final speech = FakeSpeechEngine();
      await pumpApp(
        tester,
        speech: speech,
        role: UserRole.volunteer,
        location: SimulatedLocationService(
          initialFix: fixAt(const GeoPoint(39.90001, 32.86001)),
        ),
      );
      await tester.tap(find.text('Sesli Dinle'));
      await tester.pumpAndSettle();
      expect(speech.spoken.last, contains('Ana Giriş'));
      expect(speech.spoken.last, contains('Turnikelerin solunda'));
    });

    testWidgets('Sesli Dinle izin yoksa nedenini söyler', (tester) async {
      final speech = FakeSpeechEngine();
      await pumpApp(tester, speech: speech, role: UserRole.volunteer);
      await tester.tap(find.text('Sesli Dinle'));
      await tester.pumpAndSettle();
      expect(speech.spoken.last, startsWith('Konum alınamadı.'));
    });
  });

  group('Son hedefler (gönüllü)', () {
    testWidgets('hiç rota yoksa bölüm görünmez', (tester) async {
      await pumpApp(tester, role: UserRole.volunteer);
      expect(find.text('Son hedefler'), findsNothing);
    });

    testWidgets('rota oluşturulan hedef kaydedilir, en fazla 3 tane', (
      tester,
    ) async {
      final prefs = await pumpApp(
        tester,
        size: const Size(400, 2000),
        role: UserRole.volunteer,
      );
      for (final target in ['n04', 'n05', 'n06', 'n04', 'n07']) {
        await goTo(tester, AppRoutes.pickStartFor(target));
        await tester.tap(find.text('Ana Giriş').first);
        await tester.pumpAndSettle();
      }
      expect(prefs.getStringList('recentTargets'), ['n07', 'n04', 'n06']);
    });

    testWidgets('ana sayfada listelenir, dokununca başlangıç seçilir', (
      tester,
    ) async {
      await pumpApp(
        tester,
        size: const Size(400, 1400),
        role: UserRole.volunteer,
        // n99 artık haritada yok: gösterilmez.
        prefs: {
          'recentTargets': ['n05', 'n99'],
        },
      );
      expect(find.text('Son hedefler'), findsOneWidget);
      expect(find.text('Kütüphane Girişi'), findsOneWidget);
      await tester.tap(find.text('Kütüphane Girişi'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Kütüphane Girişi'), findsWidgets);
      expect(find.text('Son hedefler'), findsNothing);
    });
  });

  group('Erişilebilirlik', () {
    const smallPhone = Size(320, 640);
    for (final inAppScale in [1.0, 1.5]) {
      testWidgets('açılış: sistem yazısı 2x, uygulama yazısı ${inAppScale}x, '
          'taşma yok', (tester) async {
        await pumpApp(
          tester,
          size: smallPhone,
          systemTextScale: 2.0,
          prefs: {...firstLaunch, 'textScale': inAppScale},
        );
        await scrollToEnd(tester);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Gönüllü Girişi'));
        await tester.pumpAndSettle();
        await scrollToEnd(tester);
        expect(tester.takeException(), isNull);
      });

      testWidgets('ana sayfa konumlu ve son hedefli: sistem yazısı 2x, '
          'uygulama yazısı ${inAppScale}x, taşma yok', (tester) async {
        await pumpApp(
          tester,
          size: smallPhone,
          systemTextScale: 2.0,
          location: SimulatedLocationService(
            initialFix: fixAt(const GeoPoint(39.90020, 32.86000)),
          ),
          prefs: {
            'textScale': inAppScale,
            'recentTargets': ['n04', 'n05', 'n06'],
          },
        );
        await scrollToEnd(tester);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (highContrast, brightness) in [
      (false, Brightness.light),
      (false, Brightness.dark),
      (true, Brightness.light),
      (true, Brightness.dark),
    ]) {
      testWidgets('açılış ve ana sayfa kuralları (yüksek kontrast: '
          '$highContrast, ${brightness.name})', (tester) async {
        final semantics = tester.ensureSemantics();
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await pumpApp(
          tester,
          size: const Size(400, 1400),
          location: SimulatedLocationService(
            initialFix: fixAt(const GeoPoint(39.90020, 32.86000)),
          ),
          prefs: {
            ...firstLaunch,
            'highContrast': highContrast,
            'recentTargets': ['n04'],
          },
        );
        Future<void> check() async {
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }

        await check();
        await tester.tap(find.text('Hemen Başla'));
        await tester.pumpAndSettle();
        await check();
        // Öğrencinin sade ana ekranı.
        expect(
          find.bySemanticsLabel('Engelsiz Kampüs · GPS açık · Demo'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(StudentHomeLabels.where), findsOneWidget);
        expect(find.bySemanticsLabel('Ayarlar'), findsOneWidget);
        semantics.dispose();
      });
    }
  });
}
