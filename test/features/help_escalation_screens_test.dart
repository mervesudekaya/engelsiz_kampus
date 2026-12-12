import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/help/help_escalation.dart';
import 'package:engelsiz_kampus/backend/help/help_session.dart';
import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/features/help/safety_call_button.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

const square = GeoPoint(39.90120, 32.86040);

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

void main() {
  group('Güvenliği Ara', () {
    testWidgets('giriş ekranında ve yardımın üç adımında her zaman görünür', (
      tester,
    ) async {
      await pumpApp(
        tester,
        size: const Size(400, 900),
        location: SimulatedLocationService(initialFix: fixAt(square)),
      );
      await tapText(tester, 'Yardım İste');
      expect(find.text(SafetyCallTexts.label), findsOneWidget, reason: 'giriş');
      await signInDemoStudent(tester);
      await goHome(tester);
      await tapText(tester, 'Yardım İste');
      expect(find.text(SafetyCallTexts.label), findsOneWidget, reason: 'tür');
      await tapText(tester, 'Kayboldum');
      expect(find.text(SafetyCallTexts.label), findsOneWidget, reason: 'onay');
      await tapText(tester, 'Evet, yardım iste');
      expect(find.text(SafetyCallTexts.label), findsOneWidget, reason: 'durum');
      // Kaydırma gerekmeden ekranda (altta sabit).
      final rect = tester.getRect(find.text(SafetyCallTexts.label));
      expect(rect.bottom, lessThanOrEqualTo(900));
    });

    testWidgets('numara yokken arama simüle edilir; ekranda ve sesli "Demo"', (
      tester,
    ) async {
      final announcements = <String>[];
      await pumpApp(
        tester,
        size: const Size(400, 900),
        screenReaderOn: true,
        announcements: announcements,
        studentSignedIn: true,
      );
      await goTo(tester, AppRoutes.help);
      expect(find.text(SafetyCallTexts.demoDetail), findsOneWidget);
      await tapText(tester, SafetyCallTexts.label);
      expect(announcements.last, SafetyCallTexts.demoResult);
      expect(find.text(SafetyCallTexts.demoResult), findsOneWidget);
    });
  });

  testWidgets('durum ekranı aşamayı gösterir; demo gönüllü "müsait değilim" '
      'deyince sıradakine geçilir', (tester) async {
    final speech = FakeSpeechEngine();
    await pumpApp(
      tester,
      size: const Size(400, 1000),
      speech: speech,
      location: SimulatedLocationService(initialFix: fixAt(square)),
      studentSignedIn: true,
    );
    await goTo(tester, AppRoutes.help);
    await tapText(tester, 'Kayboldum');
    await tapText(tester, 'Evet, yardım iste');
    expect(
      find.textContaining(helpStageLine(HelpStage.nearby, demo: true)),
      findsOneWidget,
    );
    final c = containerOf(tester);
    final first = c.read(helpSessionProvider).request!;
    expect(first.targetUids, hasLength(3));

    await tapText(tester, 'Demo: gönüllü "müsait değilim" desin');
    final after = c.read(helpSessionProvider).request!;
    expect(after.declinedBy, [first.targetUids.first]);
    expect(after.targetUids, hasLength(4), reason: 'sıradaki gönüllü eklendi');
    expect(speech.spoken, contains(helpNextVolunteerAnnouncement(demo: true)));

    // 60 sn: tüm gönüllüler; 60 sn daha: Engelli Öğrenci Birimi (Demo).
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(helpStageLine(HelpStage.all, demo: true)),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(c.read(helpSessionProvider).request!.stage, HelpStage.staff);
    expect(find.textContaining('Engelli Öğrenci Birimi'), findsOneWidget);
    expect(find.textContaining('Demo'), findsWidgets);

    // Birime haber verildikten sonra da bir gönüllü kabul edebilir.
    await tapText(tester, 'Demo: bir gönüllü kabul etsin');
    expect(c.read(helpSessionProvider).request!.status, HelpStatus.accepted);
    await tapText(tester, 'Talebi İptal Et');
  });

  testWidgets('gönüllü panelinde "Şu an müsait değilim": talep bir daha '
      'gösterilmez', (tester) async {
    await pumpApp(
      tester,
      size: const Size(400, 1400),
      location: SimulatedLocationService(initialFix: fixAt(square)),
      overrides: [
        // Yalnızca demo gönüllü müsait: talep doğrudan ona sorulur.
        demoSimulatedVolunteersProvider.overrideWithValue(const []),
      ],
    );
    await signInDemo(tester, UserRole.volunteer);
    await goTo(tester, AppRoutes.volunteer);
    await tapText(tester, 'Müsaitim');
    // Aynı telefonda öğrenci talep açar (demo).
    final c = containerOf(tester);
    final auth = c.read(authServiceProvider);
    expect((await auth.availableVolunteers()).single.uid, 'demo-gonullu');
    c
        .read(helpServiceProvider)
        .create(
          HelpRequest(
            id: 'h1',
            requesterUid: 'baska-ogrenci',
            type: HelpType.lost,
            status: HelpStatus.open,
            areaLabel: 'Merkez Meydan civarı',
            createdAt: DateTime.now(),
            stage: HelpStage.nearby,
            targetUids: const ['demo-gonullu'],
          ),
        );
    await tester.pumpAndSettle();
    expect(find.text('Talebi Kabul Et'), findsOneWidget);
    expect(
      find.textContaining('Yakında olduğun için önce sana'),
      findsOneWidget,
    );
    await tapText(tester, 'Şu an müsait değilim');
    expect(find.text('Talebi Kabul Et'), findsNothing);
    expect(find.textContaining('sıradaki gönüllüye geçiyor'), findsOneWidget);
    expect(c.read(localBackendProvider).helpRequests['h1']!.declinedBy, [
      'demo-gonullu',
    ]);
  });
}
