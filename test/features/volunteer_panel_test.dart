import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/help/help_session.dart';
import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/features/volunteer/volunteer_route_map.dart';
import 'package:engelsiz_kampus/features/volunteer/volunteer_screen.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

const square = GeoPoint(39.90120, 32.86040);
const volunteerUid = 'demo-gonullu';

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

HelpRequest request(String id, {List<String> targets = const [volunteerUid]}) =>
    HelpRequest(
      id: id,
      requesterUid: 'baska-ogrenci',
      type: HelpType.lost,
      status: HelpStatus.open,
      areaLabel: 'Merkez Meydan civarı',
      approxLatitude: square.latitude + 0.001,
      approxLongitude: square.longitude,
      createdAt: DateTime.now().subtract(const Duration(minutes: 4)),
      stage: HelpStage.nearby,
      targetUids: targets,
    );

/// Demo gönüllü olarak panele girer ve "Müsaitim"i açar.
Future<SimulatedLocationService> openPanel(WidgetTester tester) async {
  final location = SimulatedLocationService(initialFix: fixAt(square));
  await pumpApp(
    tester,
    size: const Size(400, 1600),
    location: location,
    overrides: [demoSimulatedVolunteersProvider.overrideWithValue(const [])],
  );
  await signInDemo(tester, UserRole.volunteer);
  await goTo(tester, AppRoutes.volunteer);
  await tapText(tester, 'Müsaitim');
  return location;
}

Future<void> shareStudentLocation(WidgetTester tester, String id) async {
  await containerOf(tester)
      .read(helpServiceProvider)
      .shareLocation(
        HelpLocation(
          requestId: id,
          requesterUid: 'baska-ogrenci',
          volunteerUid: volunteerUid,
          latitude: square.latitude + 0.0008,
          longitude: square.longitude,
          accuracyMeters: 5,
          updatedAt: DateTime.now(),
        ),
      );
  await tester.pumpAndSettle();
}

void main() {
  test('bekleme süresi metni', () {
    final now = DateTime(2026, 12, 12, 10, 30);
    expect(waitingText(now, now: now), 'Az önce geldi');
    expect(
      waitingText(now.subtract(const Duration(minutes: 3)), now: now),
      '3 dakikadır bekliyor',
    );
    expect(
      waitingText(now.subtract(const Duration(minutes: 125)), now: now),
      '2 saattir bekliyor',
    );
  });

  testWidgets('müsaitlik anahtarı: kapalıyken talep ve bildirim gelmez', (
    tester,
  ) async {
    final location = SimulatedLocationService(initialFix: fixAt(square));
    await pumpApp(tester, size: const Size(400, 1200), location: location);
    await signInDemo(tester, UserRole.volunteer);
    await goTo(tester, AppRoutes.volunteer);
    expect(find.textContaining('Demo: talepler'), findsOneWidget);
    expect(find.textContaining('Şu an: Müsait değilim'), findsOneWidget);
    expect(find.textContaining('sınav sırasında'), findsOneWidget);
    await tapText(tester, 'Müsaitim');
    expect(find.textContaining('Şu an: Müsaitim'), findsOneWidget);
    final c = containerOf(tester);
    expect(
      (await c.read(authServiceProvider).availableVolunteers()).map(
        (v) => v.uid,
      ),
      contains(volunteerUid),
    );
    await tapText(tester, 'Müsaitim');
    expect(find.textContaining('Şu an: Müsait değilim'), findsOneWidget);
    expect(
      (await c.read(authServiceProvider).availableVolunteers()).map(
        (v) => v.uid,
      ),
      isNot(contains(volunteerUid)),
    );
  });

  testWidgets('gelen talep: tür, yaklaşık konum, uzaklık, süre, bekleme; '
      'kabul edince rota haritası ve düğmeler', (tester) async {
    await openPanel(tester);
    final c = containerOf(tester);
    await c.read(helpServiceProvider).create(request('h1'));
    await tester.pumpAndSettle();

    expect(find.text(HelpType.lost.label), findsOneWidget);
    expect(find.text('Yaklaşık konum: Merkez Meydan civarı'), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'Uzaklık: .*yürüyerek yaklaşık \d+ dakika')),
      findsOneWidget,
    );
    expect(find.text('4 dakikadır bekliyor'), findsOneWidget);
    expect(find.text('Talebi Kabul Et'), findsOneWidget);
    expect(find.text('Şu an müsait değilim'), findsOneWidget);
    expect(find.byType(VolunteerRouteMap), findsNothing);

    await tapText(tester, 'Talebi Kabul Et');
    final accepted = c.read(localBackendProvider).helpRequests['h1']!;
    expect(accepted.acceptedBy, volunteerUid);
    expect(accepted.etaMinutes, isNotNull);
    // Kesin konum gelmeden yalnızca yaklaşık bölge.
    expect(find.byType(VolunteerRouteMap), findsOneWidget);
    expect(find.textContaining('kesin konumu henüz'), findsOneWidget);
    expect(find.textContaining('telefon numaran paylaşılmaz'), findsOneWidget);

    expect(find.textContaining('paylaşınca yol haritada'), findsOneWidget);

    await shareStudentLocation(tester, 'h1');
    // Konum gelince "paylaşınca çizilecek" mesajı kaybolur.
    expect(find.textContaining('paylaşınca yol haritada'), findsNothing);
    expect(find.textContaining('kesin konumu henüz'), findsNothing);
    expect(find.textContaining('Yol: '), findsOneWidget);

    // Demo: yola çıkma simüle edilir.
    await tapText(tester, 'Demo: yola çıkmış say');
    expect(
      c.read(localBackendProvider).helpRequests['h1']!.departedAt,
      isNotNull,
    );
    expect(find.text('Demo: yola çıkmış say'), findsNothing);

    await tapText(tester, 'Öğrencinin yanına vardım');
    expect(
      c.read(localBackendProvider).helpRequests['h1']!.arrivedAt,
      isNotNull,
    );
    expect(find.textContaining('yanına vardın'), findsOneWidget);
  });

  testWidgets('gönüllü kabul ettiği yerden uzaklaşınca otomatik "yola çıktı"', (
    tester,
  ) async {
    final location = await openPanel(tester);
    final c = containerOf(tester);
    await c.read(helpServiceProvider).create(request('h1'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Talebi Kabul Et');
    location.emit(fixAt(square));
    await tester.pumpAndSettle();
    expect(c.read(localBackendProvider).helpRequests['h1']!.departedAt, isNull);
    location.emit(fixAt(GeoPoint(square.latitude + 0.0004, square.longitude)));
    await tester.pumpAndSettle();
    expect(
      c.read(localBackendProvider).helpRequests['h1']!.departedAt,
      isNotNull,
    );
  });

  testWidgets('"Talebi bırak": onaydan sonra talep sıraya döner, öğrencinin '
      'konumu gönüllüden hemen gizlenir', (tester) async {
    await openPanel(tester);
    final c = containerOf(tester);
    await c.read(helpServiceProvider).create(request('h1'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Talebi Kabul Et');
    await shareStudentLocation(tester, 'h1');
    expect(find.byType(VolunteerRouteMap), findsOneWidget);

    // Vazgeç: hiçbir şey değişmez.
    await tapText(tester, 'Talebi bırak');
    expect(find.text('Talebi bırakmak istiyor musun?'), findsOneWidget);
    await tapText(tester, 'Vazgeç');
    expect(
      c.read(localBackendProvider).helpRequests['h1']!.status,
      HelpStatus.accepted,
    );

    await tapText(tester, 'Talebi bırak');
    await tapText(tester, 'Evet, bırak');
    final local = c.read(localBackendProvider);
    expect(local.helpRequests['h1']!.status, HelpStatus.open);
    expect(local.helpRequests['h1']!.declinedBy, [volunteerUid]);
    expect(local.helpLocations['h1'], isNull);
    expect(find.byType(VolunteerRouteMap), findsNothing);
    expect(find.textContaining('yeniden sıraya döndü'), findsOneWidget);
    // Bırakan gönüllüye aynı talep tekrar sorulmaz.
    expect(find.text('Talebi Kabul Et'), findsNothing);
  });

  for (final status in [HelpStatus.completed, HelpStatus.cancelled]) {
    testWidgets('yardım ${status.name}: konum ve harita gönüllüden gizlenir', (
      tester,
    ) async {
      await openPanel(tester);
      final c = containerOf(tester);
      await c.read(helpServiceProvider).create(request('h1'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Talebi Kabul Et');
      await shareStudentLocation(tester, 'h1');
      expect(find.textContaining('Yol: '), findsOneWidget);

      if (status == HelpStatus.completed) {
        await tapText(tester, 'Yardım tamamlandı');
      } else {
        // Öğrenci iptal eder.
        await c.read(helpServiceProvider).finish('h1', HelpStatus.cancelled);
        await tester.pumpAndSettle();
      }
      expect(c.read(localBackendProvider).helpLocations['h1'], isNull);
      expect(find.byType(VolunteerRouteMap), findsNothing);
      expect(find.textContaining('Yol: '), findsNothing);
      expect(find.text('Öğrencinin yanına vardım'), findsNothing);
    });
  }

  testWidgets('başkasına sorulan ya da başkasının kabul ettiği talep '
      'görünmez', (tester) async {
    await openPanel(tester);
    final c = containerOf(tester);
    final help = c.read(helpServiceProvider);
    await help.create(request('h1', targets: const ['baska-gonullu']));
    await help.create(request('h2').copyWith(stage: HelpStage.all));
    await tester.pumpAndSettle();
    expect(find.text('Talebi Kabul Et'), findsOneWidget);
    await help.accept('h2', 'baska-gonullu');
    await tester.pumpAndSettle();
    expect(find.text('Talebi Kabul Et'), findsNothing);
    expect(find.text('Bekleyen talep yok.'), findsOneWidget);
    expect(find.byType(VolunteerRouteMap), findsNothing);
  });

  group('öğrenci tarafı (demo)', () {
    testWidgets('demo düğmeleri: gönüllü yola çıksın, yanına varsın, talebi '
        'bıraksın; her değişiklik sesli duyurulur', (tester) async {
      final speech = FakeSpeechEngine();
      await pumpApp(
        tester,
        size: const Size(400, 1600),
        location: SimulatedLocationService(initialFix: fixAt(square)),
        speech: speech,
      );
      await signInDemoStudent(tester);
      await goTo(tester, AppRoutes.help);
      await tapText(tester, HelpType.guidance.label);
      await tapText(tester, 'Evet, yardım iste');
      await tapText(tester, 'Demo: bir gönüllü kabul etsin');
      expect(
        speech.spoken.last,
        startsWith('Demo: Ayşe yardım talebini kabul'),
      );
      expect(speech.spoken.last, contains('yaklaşık 3 dakikada yanında'));

      await tapText(tester, 'Demo: gönüllü yola çıksın');
      expect(speech.spoken.last, startsWith('Demo: Ayşe yola çıktı'));
      await tapText(tester, 'Demo: gönüllü yanına varsın');
      expect(speech.spoken.last, startsWith('Demo: Ayşe yanına vardı.'));

      final c = containerOf(tester);
      await tapText(tester, 'Demo: gönüllü talebi bıraksın');
      await tester.pumpAndSettle();
      expect(speech.spoken, contains(helpReleasedAnnouncement(demo: true)));
      final r = c.read(localBackendProvider).helpRequests.values.single;
      expect(r.status, HelpStatus.open);
      expect(c.read(localBackendProvider).helpLocations[r.id], isNull);
      expect(c.read(helpSessionProvider).sharingLocation, isFalse);
    });
  });
}
