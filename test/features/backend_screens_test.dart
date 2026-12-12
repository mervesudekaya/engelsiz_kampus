import 'package:engelsiz_kampus/app.dart';
import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/help/help_session.dart';
import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/features/admin/admin_common.dart';
import 'package:engelsiz_kampus/features/help/help_request_screen.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/backend/models/obstacle_report.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/core/widgets/accessible_dialog.dart';
import 'package:engelsiz_kampus/features/report/report_screen.dart';
import 'package:engelsiz_kampus/features/volunteer/volunteer_route_map.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

/// Merkez Meydan (n03) ile Rampa Başı (n08) arasındaki e04'ün ortası.
const onE04 = GeoPoint(39.90115, 32.86065);
const square = GeoPoint(39.90120, 32.86040);

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(EngelsizKampusApp)));

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  // Tembel listelerde öğe henüz çizilmemiş olabilir: önce kaydır.
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      // En üstteki sayfanın (ya da pencerenin) listesi; alttaki sayfalar
      // ağaçta durur, metin kutusunun kendi kaydırıcısı da atlanır.
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

Future<void> switchDemoRole(WidgetTester tester, String roleLabel) async {
  await goTo(tester, AppRoutes.signIn);
  await tapText(tester, roleLabel);
  // Öğrenci arayüzünden gönüllü / yönetici arayüzüne geçilince yığın
  // sekmeli ana sayfaya döner; aynı arayüzde kalınırsa giriş ekranı açıktır.
  if (find.text('Demo rolü').evaluate().isNotEmpty) {
    await pageBackTr(tester);
    await tester.pumpAndSettle();
  }
}

void main() {
  const tall = Size(400, 2400);

  // Engel Bildir sekmesi (gönüllü / yönetici). Öğrencinin sade akışı
  // student_screens_test.dart'ta.
  group('Engel bildirimi (demo, sekme)', () {
    testWidgets('kategori seçilir, gönderilecek bilgiler gösterilir, pending '
        'kaydedilir ve sesli onay verilir', (tester) async {
      final speech = FakeSpeechEngine();
      await pumpApp(
        tester,
        size: tall,
        speech: speech,
        role: UserRole.volunteer,
        location: SimulatedLocationService(initialFix: fixAt(onE04)),
      );
      await goTo(tester, AppRoutes.report);

      expect(
        find.textContaining('Demo: bildirim simüle edilir, kimseye gitmez.'),
        findsOneWidget,
      );
      for (final c in ReportCategory.values) {
        expect(find.text(c.label), findsOneWidget, reason: c.label);
      }

      await tapText(tester, ReportCategory.excavation.label);
      expect(
        find.text('${ReportCategory.excavation.label} (seçili)'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'Rampa önü kazılmış');
      await tapText(tester, 'Bildirimi gönder');

      expect(find.text('Şu bilgiler gönderilecek'), findsOneWidget);
      expect(find.textContaining('Kategori: Kazı çalışması'), findsOneWidget);
      expect(
        find.textContaining('Açıklama: Rampa önü kazılmış'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AccessibleDialog),
          matching: find.textContaining('En yakın yol: Merkez Meydan'),
        ),
        findsOneWidget,
      );
      await tapText(tester, 'Gönder');

      expect(find.text(reportDemoMessage), findsOneWidget);
      expect(speech.spoken.last, reportDemoMessage);
      final saved = containerOf(tester)
          .read(localBackendProvider)
          .reports
          .values
          .single;
      expect(saved.status, ReportStatus.pending);
      expect(saved.category, ReportCategory.excavation);
      expect(saved.edgeId, 'e04');
      // Onaylanmadan graf değişmez.
      expect(containerOf(tester).read(closedEdgeIdsProvider), isEmpty);
    });

    testWidgets('Vazgeç denirse hiçbir şey kaydedilmez', (tester) async {
      await pumpApp(tester, size: tall, role: UserRole.volunteer);
      await goTo(tester, AppRoutes.report);
      await tapText(tester, 'Diğer');
      await tapText(tester, 'Bildirimi gönder');
      await tapText(tester, 'Vazgeç');
      expect(
        containerOf(tester).read(localBackendProvider).reports.values,
        isEmpty,
      );
    });

    testWidgets('kategori seçilmeden gönderilemez', (tester) async {
      await pumpApp(tester, size: tall, role: UserRole.volunteer);
      await goTo(tester, AppRoutes.report);
      await tapText(tester, 'Bildirimi gönder');
      expect(find.text('Önce bir engel türü seç.'), findsOneWidget);
      expect(find.text('Şu bilgiler gönderilecek'), findsNothing);
    });

    testWidgets(
      'internet yoksa kuyruğa alınır ve GÖNDERİLMEDİĞİ açıkça gösterilir',
      (tester) async {
        final speech = FakeSpeechEngine();
        await pumpApp(
          tester,
          size: tall,
          speech: speech,
          role: UserRole.volunteer,
        );
        containerOf(tester).read(demoOfflineProvider.notifier).set(true);
        await goTo(tester, AppRoutes.report);
        await tapText(tester, 'Park etmiş araç');
        await tapText(tester, 'Bildirimi gönder');
        await tapText(tester, 'Gönder');

        expect(find.text(reportQueuedMessage), findsOneWidget);
        expect(speech.spoken.last, reportQueuedMessage);
        expect(find.textContaining('GÖNDERİLMEDİ'), findsWidgets);
        expect(
          containerOf(tester).read(localBackendProvider).reports.values,
          isEmpty,
        );

        // Ana sayfada da uyarı görünür.
        await tapTab(tester, 'Ana Sayfa');
        await tester.pumpAndSettle();
        expect(find.textContaining('GÖNDERİLMEDİ'), findsWidgets);

        // Ekran yeniden açılınca kendiliğinden dener; internet hâlâ yok.
        await goTo(tester, AppRoutes.report);
        expect(find.textContaining('GÖNDERİLMEDİ'), findsOneWidget);

        // İnternet gelince "Şimdi tekrar dene" gönderir.
        containerOf(tester).read(demoOfflineProvider.notifier).set(false);
        await tapText(tester, 'Şimdi tekrar dene');
        expect(find.textContaining('GÖNDERİLMEDİ'), findsNothing);
        expect(
          containerOf(tester).read(localBackendProvider).reports.values,
          hasLength(1),
        );
      },
    );
  });

  group('Yönetici', () {
    testWidgets('standart kullanıcı yönetici ekranını kullanamaz', (
      tester,
    ) async {
      await pumpApp(tester, size: tall);
      expect(find.text('Yönetici paneli'), findsNothing);
      await goTo(tester, AppRoutes.admin);
      expect(
        find.textContaining('yalnızca yöneticiler içindir'),
        findsOneWidget,
      );
      expect(find.text('Bekleyen bildirimler'), findsNothing);
    });

    testWidgets(
      'onaylanan tam kapanma rotadan çıkar, engel kaldırılınca geri gelir',
      (tester) async {
        await pumpApp(
          tester,
          size: tall,
          role: UserRole.volunteer,
          location: SimulatedLocationService(initialFix: fixAt(onE04)),
          overrides: [demoAdminSamplesProvider.overrideWithValue(false)],
        );
        // Kullanıcı bildirir.
        await goTo(tester, AppRoutes.report);
        await tapText(tester, 'Yol kapanması');
        await tapText(tester, 'Bildirimi gönder');
        await tapText(tester, 'Gönder');
        await tapTab(tester, 'Ana Sayfa');
        await tester.pumpAndSettle();

        // Erişilebilir rota şu an Rampa Başı'ndan (e04) geçiyor.
        await goTo(tester, AppRoutes.routeSteps('n01', 'n04', 'erisilebilir'));
        expect(find.textContaining('Rampa Başı'), findsOneWidget);
        await pageBackTr(tester);
        await tester.pumpAndSettle();

        await switchDemoRole(tester, 'Yönetici');
        await tapTab(tester, 'Profil');
        expect(find.text('Yönetici paneli'), findsOneWidget);
        await goTo(tester, AppRoutes.admin);
        await openAdminTab(tester, 'Bildirimler');
        expect(find.text('Bekleyen bildirimler'), findsOneWidget);
        expect(find.textContaining('Yol kapanması'), findsWidgets);
        await tapText(tester, 'Onayla');
        expect(find.text('Bildirimi onayla'), findsOneWidget);
        await tapText(tester, '7 gün');
        await tester.tap(
          find.descendant(
            of: find.byType(AccessibleDialog),
            matching: find.text('Onayla'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Bekleyen bildirim yok.'), findsOneWidget);
        expect(find.textContaining('Yol kapalı sayılıyor'), findsOneWidget);
        final c = containerOf(tester);
        expect(c.read(closedEdgeIdsProvider), {'e04'});
        final obstacle = c.read(localBackendProvider).obstacles.values.single;
        expect(obstacle.expiresAt.difference(obstacle.createdAt).inDays, 7);

        await pageBackTr(tester);
        await tester.pumpAndSettle();
        await goTo(tester, AppRoutes.routeSteps('n01', 'n04', 'erisilebilir'));
        expect(find.textContaining('Rampa Başı'), findsNothing);
        await pageBackTr(tester);
        await tester.pumpAndSettle();

        await goTo(tester, AppRoutes.admin);
        await openAdminTab(tester, 'Bildirimler');
        await tapText(tester, 'Engeli kaldır');
        expect(c.read(closedEdgeIdsProvider), isEmpty);
      },
    );

    testWidgets('reddedilen bildirim rotayı etkilemez', (tester) async {
      await pumpApp(
        tester,
        size: tall,
        role: UserRole.volunteer,
        location: SimulatedLocationService(initialFix: fixAt(onE04)),
        overrides: [demoAdminSamplesProvider.overrideWithValue(false)],
      );
      await goTo(tester, AppRoutes.report);
      await tapText(tester, ReportCategory.excavation.label);
      await tapText(tester, 'Bildirimi gönder');
      await tapText(tester, 'Gönder');
      await tapTab(tester, 'Ana Sayfa');
      await tester.pumpAndSettle();
      await switchDemoRole(tester, 'Yönetici');
      await goTo(tester, AppRoutes.admin);
      await openAdminTab(tester, 'Bildirimler');
      await tapText(tester, 'Reddet');
      expect(find.text('Bildirim reddedilsin mi?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AccessibleDialog),
          matching: find.text('Reddet'),
        ),
      );
      await tester.pumpAndSettle();
      final c = containerOf(tester);
      expect(
        c.read(localBackendProvider).reports.values.single.status,
        ReportStatus.rejected,
      );
      expect(c.read(closedEdgeIdsProvider), isEmpty);
    });
  });

  group('Gönüllü desteği (demo)', () {
    testWidgets(
      'onay metni gösterilmeden talep gönderilmez; kabul edilince durum '
      'doğru söylenir',
      (tester) async {
        final speech = FakeSpeechEngine();
        await pumpApp(
          tester,
          size: tall,
          speech: speech,
          location: SimulatedLocationService(initialFix: fixAt(square)),
        );
        await signInDemoStudent(tester);
        await goTo(tester, AppRoutes.help);
        expect(find.text('Ne tür yardım istiyorsun?'), findsOneWidget);
        await tapText(tester, HelpType.findEntrance.label);

        expect(find.text(helpConsentQuestion), findsOneWidget);
        final c = containerOf(tester);
        expect(c.read(localBackendProvider).helpRequests.values, isEmpty);
        // Geri: türe dönülür, hiçbir şey gönderilmez.
        await tapText(tester, 'Geri');
        expect(find.text('Ne tür yardım istiyorsun?'), findsOneWidget);
        expect(c.read(localBackendProvider).helpRequests.values, isEmpty);

        await tapText(tester, HelpType.findEntrance.label);
        await tapText(tester, 'Evet, yardım iste');
        final request = c.read(localBackendProvider).helpRequests.values.single;
        expect(request.status, HelpStatus.open);
        expect(
          find.textContaining(helpStatusMessage(HelpStatus.open, demo: true)),
          findsWidgets,
        );
        expect(c.read(localBackendProvider).helpLocations[request.id], isNull);
        expect(find.textContaining('yolda'), findsNothing);

        await tapText(tester, 'Demo: bir gönüllü kabul etsin');
        // Demo: simüle gönüllünün adı ve süresi "Demo:" ön ekiyle okunur.
        const accepted =
            'Demo: Ayşe yardım talebini kabul etti, yaklaşık 3 dakikada '
            'yanında. Bu bir simülasyon; gerçekte kimse gelmiyor.';
        expect(find.textContaining(accepted), findsWidgets);
        expect(speech.spoken.last, accepted);
        expect(
          c.read(localBackendProvider).helpLocations[request.id],
          isNotNull,
        );

        await tapText(tester, 'Yardım Tamamlandı');
        expect(c.read(localBackendProvider).helpLocations[request.id], isNull);
        expect(find.text('Ana Ekrana Dön'), findsOneWidget);
        expect(speech.spoken.join(' ').toLowerCase(), isNot(contains('yolda')));
      },
    );

    testWidgets('standart kullanıcı gönüllü ekranını kullanamaz', (
      tester,
    ) async {
      await pumpApp(tester, size: tall);
      expect(find.text('Gönüllü paneli'), findsNothing);
      await goTo(tester, AppRoutes.volunteer);
      expect(
        find.textContaining('Bu ekran gönüllüler içindir'),
        findsOneWidget,
      );
      expect(find.text('Müsaitim'), findsNothing);
    });

    testWidgets(
      'gönüllü müsait olunca yaklaşık bölgeyi görür, kabul edince kesin '
      'konumu görür',
      (tester) async {
        await pumpApp(
          tester,
          size: tall,
          location: SimulatedLocationService(initialFix: fixAt(square)),
        );
        // Öğrenci talep açar.
        await signInDemoStudent(tester);
        await goTo(tester, AppRoutes.help);
        await tapText(tester, HelpType.guidance.label);
        await tapText(tester, 'Evet, yardım iste');
        await goHome(tester);

        await switchDemoRole(tester, 'Gönüllü');
        await goHome(tester);
        await tapTab(tester, 'Profil');
        await tapText(tester, 'Gönüllü paneli');
        expect(
          find.text('Talepleri görmek için "Müsaitim"i aç.'),
          findsOneWidget,
        );
        await tapText(tester, 'Müsaitim');
        // Kademeli destek: talep önce talep anında müsait olan en yakın
        // gönüllülere soruldu; sonradan müsait olan gönüllü henüz görmez.
        expect(find.text('Bekleyen talep yok.'), findsOneWidget);
        // 60 saniye sonra tüm müsait gönüllülere açılır.
        await tester.pump(const Duration(seconds: 61));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(RegExp(r'Yaklaşık konum: .* civarı')),
          findsOneWidget,
        );
        expect(find.textContaining('Uzaklık:'), findsOneWidget);
        // Test saati gerçek zamanlı: talep "az önce" geldi.
        expect(find.text('Az önce geldi'), findsOneWidget);
        expect(find.text('Öğrencinin yanına vardım'), findsNothing);

        await tapText(tester, 'Talebi Kabul Et');
        await tester.pumpAndSettle();
        expect(find.byType(VolunteerRouteMap), findsOneWidget);
        expect(find.textContaining('Yol: '), findsOneWidget);
        expect(find.text('Öğrencinin yanına vardım'), findsOneWidget);

        await tapText(tester, 'Yardım tamamlandı');
        expect(find.byType(VolunteerRouteMap), findsNothing);
        expect(find.text('Yardım tamamlandı'), findsNothing);
        final local = containerOf(tester).read(localBackendProvider);
        expect(local.helpLocations.values, isEmpty);
        expect(local.helpRequests.values.single.status, HelpStatus.completed);
      },
    );
  });

  group('Yeni ekranlarda erişilebilirlik', () {
    const smallPhone = Size(320, 640);
    final screens = {
      'engel bildir': AppRoutes.quickReport,
      'yardım iste': AppRoutes.help,
      'öğrenci girişi': AppRoutes.studentSignIn,
      'giriş': AppRoutes.signIn,
      'gönüllü (yetkisiz)': AppRoutes.volunteer,
      'yönetici (yetkisiz)': AppRoutes.admin,
    };

    for (final MapEntry(key: name, value: location) in screens.entries) {
      testWidgets('$name: sistem yazısı 2x, uygulama yazısı 1.5x, taşma yok', (
        tester,
      ) async {
        await pumpApp(
          tester,
          size: smallPhone,
          systemTextScale: 2.0,
          prefs: {'textScale': 1.5},
          studentSignedIn: location == AppRoutes.help,
        );
        await goTo(tester, location);
        await scrollToEnd(tester);
        expect(tester.takeException(), isNull);
      });
    }

    for (final role in ['Gönüllü', 'Yönetici']) {
      testWidgets('$role panelleri büyük yazıda taşmaz', (tester) async {
        await pumpApp(
          tester,
          size: smallPhone,
          systemTextScale: 2.0,
          prefs: {'textScale': 1.5},
          role: UserRole.volunteer,
          location: SimulatedLocationService(initialFix: fixAt(onE04)),
        );
        // İçerik olsun diye birer bildirim ve talep.
        await goTo(tester, AppRoutes.report);
        await tapText(tester, 'Yol kapanması');
        await tapText(tester, 'Bildirimi gönder');
        await tapText(tester, 'Gönder');
        await tapTab(tester, 'Ana Sayfa');
        await tester.pumpAndSettle();
        await switchDemoRole(tester, role);
        await goTo(
          tester,
          role == 'Gönüllü' ? AppRoutes.volunteer : AppRoutes.admin,
        );
        if (role == 'Gönüllü') {
          await tapText(tester, 'Müsaitim');
          await scrollToEnd(tester);
          expect(tester.takeException(), isNull);
        } else {
          // Demo örnek verileriyle her sekme.
          for (final tab in ['Özet', 'Talepler', 'Bildirimler', 'Gönüllüler']) {
            await openAdminTab(tester, tab);
            await scrollToEnd(tester);
            expect(tester.takeException(), isNull, reason: tab);
          }
        }
      });
    }

    testWidgets(
      'onay pencereleri büyük yazıda taşmaz, butonlara dokunulabilir',
      (tester) async {
        await pumpApp(
          tester,
          size: smallPhone,
          systemTextScale: 2.0,
          prefs: {'textScale': 1.5},
          location: SimulatedLocationService(initialFix: fixAt(onE04)),
          overrides: [demoAdminSamplesProvider.overrideWithValue(false)],
        );
        // Yardım onayı: soru ve iki büyük düğme görünür, Vazgeç çalışır.
        await signInDemoStudent(tester);
        await goTo(tester, AppRoutes.help);
        await tapText(tester, HelpType.guidance.label);
        expect(find.text(helpConsentQuestion), findsOneWidget);
        await scrollToEnd(tester);
        expect(tester.takeException(), isNull);
        await tapText(tester, 'Vazgeç');
        expect(find.text(helpConsentQuestion), findsNothing);

        // Öğrencinin bildirimi + yönetici onayı (süre seçenekleri ve anahtar).
        await goTo(tester, AppRoutes.quickReport);
        await tapText(tester, 'Yol kapalı');
        await scrollToEnd(tester);
        expect(tester.takeException(), isNull);
        await tapText(tester, 'Evet, gönder');
        await goHome(tester);
        await switchDemoRole(tester, 'Yönetici');
        await goTo(tester, AppRoutes.admin);
        await openAdminTab(tester, 'Bildirimler');
        await tapText(tester, 'Onayla');
        expect(find.text('Yolu tamamen kapatıyor'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tapText(tester, '30 gün');
        final approve = find.descendant(
          of: find.byType(AccessibleDialog),
          matching: find.text('Onayla'),
        );
        await tester.ensureVisible(approve);
        await tester.pumpAndSettle();
        await tester.tap(approve);
        await tester.pumpAndSettle();
        expect(containerOf(tester).read(closedEdgeIdsProvider), {'e04'});
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('dokunma alanı, etiket ve kontrast kuralları', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, size: const Size(400, 2400));
      for (final location in [AppRoutes.studentSignIn, AppRoutes.signIn]) {
        await goTo(tester, location);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }
      await signInDemoStudent(tester);
      for (final location in [AppRoutes.quickReport, AppRoutes.help]) {
        await goTo(tester, location);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }
      semantics.dispose();
    });
  });
}
