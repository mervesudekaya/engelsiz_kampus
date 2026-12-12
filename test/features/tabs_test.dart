import 'package:engelsiz_kampus/app.dart';
import 'package:engelsiz_kampus/backend/auth/auth_service.dart';
import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/help/help_session.dart';
import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/core/router/app_router.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/core/widgets/app_bottom_nav.dart';
import 'package:engelsiz_kampus/features/help/help_request_screen.dart';
import 'package:engelsiz_kampus/features/help/volunteer_support_screen.dart';
import 'package:engelsiz_kampus/features/map/map_screen.dart';
import 'package:engelsiz_kampus/features/map/selected_route.dart';
import 'package:engelsiz_kampus/features/route_comparison/route_plan.dart';
import 'package:engelsiz_kampus/guidance/tts_service.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(EngelsizKampusApp)));

/// Adrese "go" ile gider (yığını temizler; sekmeye dönmek için).
Future<void> goToTab(WidgetTester tester, String location) async {
  containerOf(tester).read(appRouterProvider).go(location);
  await tester.pumpAndSettle();
}

/// Demo: gönüllü kendi telefonunda "Müsaitim" der, sonra kullanıcıya dönülür.
Future<void> makeVolunteerAvailable(WidgetTester tester) async {
  final auth = containerOf(tester).read(authServiceProvider) as DemoAuthService;
  final previous = auth.currentUser.role;
  auth.switchRole(UserRole.volunteer);
  await auth.setAvailable(true);
  auth.switchRole(previous);
  await tester.pumpAndSettle();
}

/// Ana Giriş'ten Mühendislik Fakültesi Girişi'ne rota oluşturur (gerçek
/// akış: hedef seç -> başlangıç seç).
Future<void> createRoute(WidgetTester tester) async {
  await goTo(tester, AppRoutes.pickStartFor('n04'));
  final start = find.text('Ana Giriş');
  // Küçük ekranda / büyük yazıda öğe henüz çizilmemiş olabilir.
  if (start.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      start,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(start.first);
  await tester.pumpAndSettle();
  await tester.tap(start.first);
  await tester.pumpAndSettle();
}

Finder navText(String label) =>
    find.descendant(of: find.byType(AppBottomNav), matching: find.text(label));

void main() {
  const tall = Size(400, 1600);

  group('Alt menü', () {
    testWidgets('beş sekme sırayla açılır, başlıklar doğru', (tester) async {
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      for (final (tab, title) in [
        ('Harita', 'Harita & Rota'),
        ('Bildir', 'Engel Bildir'),
        ('Yardım', 'Gönüllü Desteği'),
        ('Profil', 'Profil'),
      ]) {
        await tapTab(tester, tab);
        expect(
          find.descendant(
            of: find.byType(Scaffold).first,
            matching: find.text(title),
          ),
          findsWidgets,
          reason: tab,
        );
      }
      await tapTab(tester, 'Ana Sayfa');
      expect(find.text('Nereye gitmek istiyorsun?'), findsOneWidget);
    });

    testWidgets('ekran okuyucu sekmeyi sırası ve seçili durumuyla okur', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      await tapTab(tester, 'Harita');
      final labels = [
        "Ana Sayfa, sekme, 5 sekmeden 1.'si",
        "Harita, sekme, 5 sekmeden 2.'si",
        "Bildir, sekme, 5 sekmeden 3.'sü",
        "Yardım, sekme, 5 sekmeden 4.'sü",
        "Profil, sekme, 5 sekmeden 5.'si",
      ];
      for (final (i, label) in labels.indexed) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(label)),
          isSemantics(isButton: true, isSelected: i == 1, hasTapAction: true),
          reason: label,
        );
      }
      semantics.dispose();
    });

    testWidgets('seçili sekme renk dışında kalın yazıyla da belli olur', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      FontWeight? weight(String label) =>
          tester.widget<Text>(navText(label)).style?.fontWeight;
      expect(weight('Ana Sayfa'), FontWeight.w800);
      expect(weight('Harita'), isNot(FontWeight.w800));
      await tapTab(tester, 'Harita');
      expect(weight('Harita'), FontWeight.w800);
      expect(weight('Ana Sayfa'), isNot(FontWeight.w800));
    });

    testWidgets('sekme değişince her sekmenin durumu korunur', (tester) async {
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      await tapTab(tester, 'Bildir');
      await tester.tap(find.text('Park etmiş araç'));
      await tester.pumpAndSettle();
      expect(find.text('Park etmiş araç (seçili)'), findsOneWidget);
      await tapTab(tester, 'Harita');
      await tapTab(tester, 'Bildir');
      expect(find.text('Park etmiş araç (seçili)'), findsOneWidget);
    });

    testWidgets('hedef seçerken ve aktif navigasyonda alt menü gizlenir', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      expect(find.byType(AppBottomNav), findsOneWidget);
      await goTo(tester, AppRoutes.pickTarget);
      expect(find.byType(AppBottomNav), findsNothing);
      await goTo(tester, AppRoutes.navigate('n01', 'n04', 'erisilebilir'));
      expect(find.byType(AppBottomNav), findsNothing);
    });

    testWidgets('Türkçe sıra eki', (tester) async {
      expect(
        [for (var i = 1; i <= 5; i++) turkishOrdinalOf(i)],
        ["1.'si", "2.'si", "3.'sü", "4.'sü", "5.'si"],
      );
    });
  });

  group('Profil', () {
    testWidgets('öğrenci sekmelere gidemez: sade ana ekrana yönlenir', (
      tester,
    ) async {
      await pumpApp(tester, size: tall);
      expect(find.byType(AppBottomNav), findsNothing);
      for (final tab in [
        AppRoutes.staffHome,
        AppRoutes.map,
        AppRoutes.report,
        AppRoutes.helpTab,
        AppRoutes.profile,
      ]) {
        await goTo(tester, tab);
        expect(find.byType(AppBottomNav), findsNothing, reason: tab);
        expect(find.text('Nereye gitmek istiyorsun?'), findsOneWidget);
      }
    });

    testWidgets('gönüllü: ayar satırları ve Hakkında', (tester) async {
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      await tapTab(tester, 'Profil');
      for (final item in [
        'Erişilebilirlik',
        'Ses',
        'Titreşim',
        'Rota Tercihleri',
        'Gizlilik',
        'Hakkında',
      ]) {
        expect(find.text(item), findsOneWidget, reason: item);
      }
      expect(find.text('Yönetim ve Araştırma'), findsNothing);
      expect(find.text('Rota Analizi'), findsNothing);
    });

    testWidgets('gönüllü: gönüllü paneli var, yönetim bölümü yok', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      await signInDemo(tester, UserRole.volunteer);
      await tapTab(tester, 'Profil');
      expect(find.text('Gönüllü'), findsOneWidget);
      expect(find.text('Gönüllü paneli'), findsOneWidget);
      expect(find.text('Gönüllü Girişi'), findsNothing);
      expect(find.text('Yönetim ve Araştırma'), findsNothing);
    });

    testWidgets('yönetici: "Yönetim ve Araştırma" altında panel ve analiz', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      await signInDemo(tester, UserRole.admin);
      await tapTab(tester, 'Profil');
      expect(find.text('Yönetici'), findsOneWidget);
      expect(find.text('Yönetim ve Araştırma'), findsOneWidget);
      expect(find.text('Yönetici paneli'), findsOneWidget);
      expect(find.text('Rota Analizi'), findsOneWidget);
      // Çıkış yapınca öğrencinin sade ana ekranına döner (alt menü yok).
      await tester.ensureVisible(find.text('Çıkış yap'));
      await tester.tap(find.text('Çıkış yap'));
      await tester.pumpAndSettle();
      expect(find.byType(AppBottomNav), findsNothing);
      expect(find.text('Nereye gitmek istiyorsun?'), findsOneWidget);
    });

    testWidgets('satırlar ilgili ayar bölümünü açar', (tester) async {
      final speech = FakeSpeechEngine();
      final vibrator = FakeVibrator();
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        size: tall,
        speech: speech,
        vibrator: vibrator,
      );
      await tapTab(tester, 'Profil');

      await tester.tap(find.text('Ses'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hızlı'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sesi dene'));
      await tester.pumpAndSettle();
      expect(speech.rate, SpeechRate.fast.engineRate);
      expect(speech.spoken.last, contains('Sesli yönlendirme örneği'));
      await pageBackTr(tester);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Titreşim'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Titreşimi dene'));
      await tester.pumpAndSettle();
      expect(vibrator.patterns, hasLength(1));
      await tester.tap(find.text('Titreşimli uyarılar'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<OutlinedButton>(
              find.ancestor(
                of: find.text('Titreşimi dene'),
                matching: find.byType(OutlinedButton),
              ),
            )
            .onPressed,
        isNull,
      );
      await pageBackTr(tester);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Rota Tercihleri'));
      await tester.pumpAndSettle();
      expect(find.text('Merdivenleri asla kullanma'), findsOneWidget);
      // Bölüm sayfası yalnızca o bölümü gösterir.
      expect(find.text('Yüksek kontrast'), findsNothing);
    });
  });

  group('Harita & Rota', () {
    testWidgets('rota yokken özet ve kart açıklaması', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      await tapTab(tester, 'Harita');
      expect(
        find.bySemanticsLabel(
          'Kampüs haritası. Henüz rota seçilmedi. Konumun alınamadı.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Sesle veya dokunarak erişilebilir rota başlat'),
        findsOneWidget,
      );
      expect(find.text('© OpenStreetMap katkıcıları'), findsOneWidget);
      expect(find.byTooltip('Konumuma dön'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('rota yokken Sesli Yönlendirme önce hedef seçtirir', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      await tapTab(tester, 'Harita');
      await tester.tap(find.text('Sesli Yönlendirme'));
      await tester.pumpAndSettle();
      expect(find.byType(AppBottomNav), findsNothing);
      expect(find.text('Kütüphane Girişi'), findsWidgets); // hedef listesi
    });

    testWidgets('oluşturulan rota haritada; özet rota motorundan gelir', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(
        tester,
        role: UserRole.volunteer,
        size: tall,
        location: SimulatedLocationService(
          initialFix: fixAt(const GeoPoint(39.90020, 32.86000)),
        ),
      );
      await createRoute(tester);
      // Karşılaştırmadan sekmeye dön.
      await goToTab(tester, AppRoutes.map);
      final c = containerOf(tester);

      final selected = c.read(selectedRouteProvider)!;
      expect(selected.startId, 'n01');
      expect(selected.targetId, 'n04');
      expect(selected.kind, RouteKind.accessible);
      final (_, plan) = c.read(selectedRoutePlanProvider)!;
      final meters = plan.stats(RouteKind.accessible).distanceMeters.round();
      expect(
        find.bySemanticsLabel(
          'Kampüs haritası. Hedef: Mühendislik Fakültesi Girişi. $meters '
          'metrelik erişilebilir rota gösteriliyor. Konumun mavi noktayla '
          'gösteriliyor.',
        ),
        findsOneWidget,
      );
      final graph = c.read(routingGraphProvider);
      final summary = routeCardSummary(graph, selected, plan);
      expect(
        summary,
        startsWith('Mühendislik Fakültesi Girişi · $meters m · '),
      );
      expect(find.text(summary), findsOneWidget);

      // Sesli Yönlendirme aktif navigasyonu başlatır; alt menü gizlenir.
      await tester.tap(find.text('Sesli Yönlendirme'));
      await tester.pumpAndSettle();
      expect(find.byType(AppBottomNav), findsNothing);
      semantics.dispose();
    });
  });

  group('Gönüllü Desteği', () {
    testWidgets('müsait gönüllü yok: gri rozet, dürüst açıklama, Demo', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      await tapTab(tester, 'Yardım');
      expect(find.text('Müsait gönüllü yok'), findsOneWidget);
      expect(find.text(helpCardNoVolunteer), findsOneWidget);
      expect(find.text('Demo'), findsOneWidget);
      expect(find.textContaining('yolda'), findsNothing);
    });

    testWidgets('müsait gönüllü varsa gerçek sayı yeşil rozette', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      await tapTab(tester, 'Yardım');
      await makeVolunteerAvailable(tester);
      expect(find.text('1 Müsait'), findsOneWidget);
      expect(find.bySemanticsLabel('1 gönüllü müsait'), findsOneWidget);
      expect(find.text(helpCardDescription), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('çevrimdışıyken "Çevrimdışı" rozeti', (tester) async {
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      await tapTab(tester, 'Yardım');
      containerOf(tester).read(demoOfflineProvider.notifier).set(true);
      await tester.pumpAndSettle();
      expect(find.text('Çevrimdışı'), findsOneWidget);
      expect(find.textContaining('Müsait'), findsNothing);
    });

    testWidgets('kartın tamamı tek düğme; akış onaysız konum göndermez, '
        'sonra talep takip kartı görünür ve iptal edilir', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(
        tester,
        // Talep sahibi demo gönüllüden farklı kişi olsun (yönetici).
        role: UserRole.admin,
        size: tall,
        location: SimulatedLocationService(
          initialFix: fixAt(const GeoPoint(39.90120, 32.86040)),
        ),
      );
      await tapTab(tester, 'Yardım');
      expect(
        tester.getSemantics(find.bySemanticsLabel('Gönüllüden yardım iste')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      await tester.tap(find.text('Gönüllüden\nYardım İste'));
      await tester.pumpAndSettle();

      // Üç adımlı akış: yardım türü, sonra konum onayı.
      await tester.tap(find.text(HelpType.findEntrance.label));
      await tester.pumpAndSettle();
      expect(find.text(helpConsentQuestion), findsOneWidget);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      final local = containerOf(tester).read(localBackendProvider);
      expect(local.helpRequests.values, isEmpty);
      // Vazgeç akıştan çıkar; büyük kart yerinde.
      expect(find.text('Gönüllüden\nYardım İste'), findsOneWidget);

      await tester.tap(find.text('Gönüllüden\nYardım İste'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(HelpType.findEntrance.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Evet, yardım iste'));
      await tester.pumpAndSettle();
      // 3. adım: durum ekranı; Geri ile sekmeye dönülür.
      expect(
        find.text(helpStatusMessage(HelpStatus.open, demo: true)),
        findsOneWidget,
      );
      await tester.tap(find.text('Geri'));
      await tester.pumpAndSettle();

      // Yardım sekmesinde büyük kart yerine takip kartı.
      expect(find.byType(AppBottomNav), findsOneWidget);
      expect(find.text('Yardım talebin'), findsOneWidget);
      expect(find.text('Gönüllüden\nYardım İste'), findsNothing);
      expect(
        find.text(helpStatusMessage(HelpStatus.open, demo: true)),
        findsOneWidget,
      );
      expect(find.text('Eşleşen gönüllü: henüz yok.'), findsOneWidget);
      expect(local.helpLocations.values, isEmpty);

      // Demo: bir gönüllü kabul eder.
      await tester.tap(find.text('Demo: bir gönüllü kabul etsin'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Demo: Eşleşen gönüllü: Ayşe, yaklaşık 3 dakikada yanında '
          '(simüle edildi).',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('İptal Et'));
      await tester.pumpAndSettle();
      expect(
        find.text(helpStatusMessage(HelpStatus.cancelled, demo: true)),
        findsOneWidget,
      );
      expect(local.helpLocations.values, isEmpty);
      await tester.tap(find.text('Yeni talep oluştur'));
      await tester.pumpAndSettle();
      expect(find.text('Gönüllüden\nYardım İste'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('gizlilik notu dokununca açıklama açılır', (tester) async {
      await pumpApp(tester, role: UserRole.volunteer, size: tall);
      await tapTab(tester, 'Yardım');
      await tester.tap(find.text('Konumun yalnızca onayınla paylaşılır'));
      await tester.pumpAndSettle();
      expect(find.text('Konum gizliliği'), findsOneWidget);
      await tester.tap(find.text('Tamam'));
      await tester.pumpAndSettle();
      expect(find.text('Konum gizliliği'), findsNothing);
    });
  });

  group('Büyük yazı (320x640, sistem 2x, uygulama 1.5x)', () {
    const smallPhone = Size(320, 640);
    final cases = <String, Future<void> Function(WidgetTester)>{
      'harita (rota yok)': (t) => tapTab(t, 'Harita'),
      'harita (rota var)': (t) async {
        await createRoute(t);
        await goToTab(t, AppRoutes.map);
      },
      'yardım (gönüllü yok)': (t) => tapTab(t, 'Yardım'),
      'yardım (gönüllü var)': (t) async {
        await tapTab(t, 'Yardım');
        await makeVolunteerAvailable(t);
      },
      'yardım (aktif talep)': (t) async {
        await containerOf(t)
            .read(helpSessionProvider.notifier)
            .start(HelpType.guidance);
        await tapTab(t, 'Yardım');
      },
      'bildir': (t) => tapTab(t, 'Bildir'),
      'profil (gönüllü)': (t) => tapTab(t, 'Profil'),
      'profil (yönetici)': (t) async {
        await signInDemo(t, UserRole.admin);
        await tapTab(t, 'Profil');
      },
      'ayar bölümü: ses': (t) => goTo(t, AppRoutes.settingsSection('ses')),
      'ayar bölümü: gizlilik': (t) =>
          goTo(t, AppRoutes.settingsSection('gizlilik')),
    };
    for (final MapEntry(key: name, value: open) in cases.entries) {
      testWidgets('$name: taşma yok', (tester) async {
        await pumpApp(
          tester,
          role: UserRole.volunteer,
          size: smallPhone,
          systemTextScale: 2.0,
          prefs: {'textScale': 1.5},
          location: SimulatedLocationService(
            initialFix: fixAt(const GeoPoint(39.90020, 32.86000)),
          ),
        );
        await open(tester);
        expect(tester.takeException(), isNull);
        await scrollToEnd(tester);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Erişilebilirlik kuralları', () {
    for (final (highContrast, brightness) in [
      (false, Brightness.light),
      (false, Brightness.dark),
      (true, Brightness.light),
      (true, Brightness.dark),
    ]) {
      testWidgets('sekmeler (yüksek kontrast: $highContrast, '
          '${brightness.name})', (tester) async {
        final semantics = tester.ensureSemantics();
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await pumpApp(
          tester,
          role: UserRole.volunteer,
          size: tall,
          prefs: {'highContrast': highContrast},
          location: SimulatedLocationService(
            initialFix: fixAt(const GeoPoint(39.90020, 32.86000)),
          ),
        );
        await createRoute(tester);
        await goToTab(tester, AppRoutes.home);
        for (final tab in ['Harita', 'Bildir', 'Yardım', 'Profil']) {
          await tapTab(tester, tab);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
        semantics.dispose();
      });
    }
  });
}
