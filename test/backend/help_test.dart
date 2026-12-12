import 'package:engelsiz_kampus/backend/auth/access_policy.dart';
import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/help/approximate_area.dart';
import 'package:engelsiz_kampus/backend/help/help_escalation.dart';
import 'package:engelsiz_kampus/backend/help/help_eta.dart';
import 'package:engelsiz_kampus/backend/help/help_service.dart';
import 'package:engelsiz_kampus/backend/help/help_session.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/core/data/campus_graph_provider.dart';
import 'package:engelsiz_kampus/core/services/service_providers.dart';
import 'package:engelsiz_kampus/core/settings/app_settings.dart';
import 'package:engelsiz_kampus/guidance/haptic_service.dart';
import 'package:engelsiz_kampus/guidance/tts_service.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart' show demoGraphJson;

const square = GeoPoint(39.90120, 32.86040); // Merkez Meydan

HelpRequest request(String id, {String requester = 'u1'}) => HelpRequest(
  id: id,
  requesterUid: requester,
  type: HelpType.guidance,
  status: HelpStatus.open,
  areaLabel: 'Merkez Meydan civarı',
  approxLatitude: 39.901,
  approxLongitude: 32.861,
  createdAt: DateTime(2026, 12, 4, 10),
);

void main() {
  group('Yaklaşık bölge', () {
    final graph = parseCampusGraph(demoGraphJson);

    test('kesin konum değil, ızgara merkezi ve "civarı" etiketi gider', () {
      final area = approximateArea(graph, offsetPoint(square, 45, 7));
      expect(area.label, endsWith('civarı'));
      expect(area.latitude, isNot(square.latitude));
      // Yuvarlanmış nokta 4 basamaklı.
      expect(
        area.latitude.toString().split('.').last.length,
        lessThanOrEqualTo(4),
      );
    });

    test('birbirine yakın iki kişi aynı bölgede görünür', () {
      final a = approximateArea(graph, offsetPoint(square, 0, 3));
      final b = approximateArea(graph, offsetPoint(square, 0, 15));
      expect(a.latitude, b.latitude);
      expect(a.longitude, b.longitude);
      expect(a.label, b.label);
    });

    test('konum yoksa "Konum bilinmiyor"', () {
      expect(approximateArea(graph, null).label, 'Konum bilinmiyor');
    });
  });

  test('durum cümlelerinde "yolda" gibi yanlış bilgi yok', () {
    for (final status in HelpStatus.values) {
      final text = helpStatusMessage(status).toLowerCase();
      expect(text, isNot(contains('yolda')));
      expect(text, isNot(contains('geliyor')));
      expect(text, isNot(contains('dakika içinde')));
    }
    expect(helpStatusMessage(HelpStatus.open), startsWith('Gönüllü aranıyor.'));
    expect(helpStatusMessage(HelpStatus.open), contains('henüz kabul eden'));
    expect(
      helpConsentText,
      'Talebin kabul edilirse konumun yalnızca eşleştiğin gönüllüyle, '
      'yardım süresince paylaşılır.',
    );
  });

  group('kabul cümlesi', () {
    final accepted = request('h1')
        .copyWith(status: HelpStatus.accepted, acceptedBy: 'vol1');

    test('gönüllünün adı ve tahmini süresi varsa söylenir', () {
      expect(
        helpStatusSentence(
          accepted.copyWith(volunteerName: 'Ayşe', etaMinutes: 3),
        ),
        'Ayşe yardım talebini kabul etti, yaklaşık 3 dakikada yanında. '
        'Konumun yalnızca bu gönüllüyle paylaşılıyor.',
      );
    });

    test('ad ya da süre bilinmiyorsa uydurulmaz', () {
      expect(
        helpStatusSentence(accepted),
        'Bir gönüllü yardım talebini kabul etti. Konumun yalnızca bu '
        'gönüllüyle paylaşılıyor.',
      );
      expect(
        helpStatusSentence(accepted.copyWith(volunteerName: 'Ayşe')),
        startsWith('Ayşe yardım talebini kabul etti.'),
      );
    });

    test('ad yalnızca ilk sözcük; süre gönüllünün konumundan', () {
      expect(volunteerFirstName('Ayşe Yılmaz'), 'Ayşe');
      expect(volunteerFirstName('  '), isNull);
      expect(volunteerFirstName(null), isNull);
      // ~222 m kuş uçuşu x 1,3 / 1,2 m/sn = ~4 dk.
      expect(estimateEtaMinutes(const GeoPoint(39.9, 32.86), 39.902, 32.86), 5);
      expect(estimateEtaMinutes(null, 39.902, 32.86), isNull);
      expect(
        estimateEtaMinutes(const GeoPoint(39.9, 32.86), null, null),
        isNull,
      );
      // Aynı yer: en az 1 dakika.
      expect(estimateEtaMinutes(const GeoPoint(39.9, 32.86), 39.9, 32.86), 1);
    });

    test('Firestore\'a ad ve süre yazılır, geri okunur', () {
      final back = HelpRequest.fromFirestore(
        'h1',
        accepted.copyWith(volunteerName: 'Ayşe', etaMinutes: 3).toFirestore(),
      );
      expect(back.volunteerName, 'Ayşe');
      expect(back.etaMinutes, 3);
    });
  });

  group('Firebase yardım servisi (sahte Firestore)', () {
    // Sahte Firestore, transaction'lar arasındaki gerçek yarışı taklit
    // etmez; burada sıralı kabul denenir. Gerçek eşzamanlı durum Firestore
    // transaction'ı + kurallarla korunur ve emulator_test/ altında sınanır.
    test('ikinci gönüllü kabul edilmiş talebi alamaz (transaction)', () async {
      final db = FakeFirebaseFirestore();
      final help = FirebaseHelpService(db);
      await help.create(request('h1'));

      expect(await help.accept('h1', 'vol1'), AcceptOutcome.accepted);
      expect(await help.accept('h1', 'vol2'), AcceptOutcome.alreadyTaken);
      final saved = (await db.doc('help_requests/h1').get()).data()!;
      expect(saved['status'], 'accepted');
      expect(saved['acceptedBy'], 'vol1');
    });

    test('olmayan talep "bulunamadı" döner', () async {
      final help = FirebaseHelpService(FakeFirebaseFirestore());
      expect(await help.accept('yok', 'vol1'), AcceptOutcome.notFound);
    });

    test('talepte kesin konum yok; kesin konum help_locations\'ta ve '
        'bitince silinir', () async {
      final db = FakeFirebaseFirestore();
      final help = FirebaseHelpService(db);
      await help.create(request('h1'));
      final fields = (await db.doc('help_requests/h1').get()).data()!.keys;
      expect(fields, isNot(contains('latitude')));
      expect(fields, isNot(contains('longitude')));

      await help.accept('h1', 'vol1');
      await help.shareLocation(
        HelpLocation(
          requestId: 'h1',
          requesterUid: 'u1',
          volunteerUid: 'vol1',
          latitude: 39.90123,
          longitude: 32.86045,
          updatedAt: DateTime(2026),
        ),
      );
      expect((await db.doc('help_locations/h1').get()).exists, isTrue);

      await help.finish('h1', HelpStatus.completed);
      expect((await db.doc('help_locations/h1').get()).exists, isFalse);
      expect(
        (await db.doc('help_requests/h1').get()).data()!['status'],
        'completed',
      );
    });

    test('gönüllü listesinde yalnızca açık talepler', () async {
      final db = FakeFirebaseFirestore();
      final help = FirebaseHelpService(db);
      await help.create(request('h1'));
      await help.create(request('h2'));
      await help.accept('h2', 'vol1');
      expect((await help.watchOfferedTo('vol1').first).map((r) => r.id), [
        'h1',
      ]);
      expect((await help.watchAcceptedBy('vol1').first).map((r) => r.id), [
        'h2',
      ]);
    });
  });

  group('Yerel (demo) yardım servisi', () {
    test(
      'kendi talebini kabul edemez, kabul edilmeden konum paylaşılamaz',
      () async {
        final local = LocalBackend();
        final help = LocalHelpService(
          requests: local.helpRequests,
          locations: local.helpLocations,
        );
        await help.create(request('h1'));
        expect(await help.accept('h1', 'u1'), AcceptOutcome.alreadyTaken);
        expect(
          () => help.shareLocation(
            HelpLocation(
              requestId: 'h1',
              requesterUid: 'u1',
              volunteerUid: 'vol1',
              latitude: 0,
              longitude: 0,
              updatedAt: DateTime(2026),
            ),
          ),
          throwsStateError,
        );
        expect(await help.accept('h1', 'vol1'), AcceptOutcome.accepted);
        expect(await help.accept('h1', 'vol2'), AcceptOutcome.alreadyTaken);
      },
    );
  });

  group('Talep sahibi oturumu', () {
    late ProviderContainer c;
    late FakeSpeechEngine speech;
    var config = const HelpEscalationConfig();
    late SimulatedLocationService location;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      speech = FakeSpeechEngine();
      config = const HelpEscalationConfig();
      location = SimulatedLocationService(initialFix: fixAt(square));
      c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          campusGraphJsonProvider.overrideWith((ref) async => demoGraphJson),
          locationServiceProvider.overrideWithValue(location),
          helpEscalationConfigProvider.overrideWith((ref) => config),
          ttsServiceProvider.overrideWithValue(TtsService(speech)),
          hapticServiceProvider.overrideWithValue(
            HapticService(FakeVibrator()),
          ),
        ],
      );
      await c.read(campusGraphProvider.future);
      // "Yardım İste" öğrenci maili ile giriş ister (demo: simüle).
      await c
          .read(authServiceProvider)
          .signInWithEmail(
            '123456789@ogr.kastamonu.edu.tr',
            'sifre123',
            kind: AccountKind.student,
          );
      c.listen(helpSessionProvider, (_, _) {});
    });

    tearDown(() => c.dispose());

    test('talep açılır, gönüllü kabul edince konum yalnızca ona paylaşılır, '
        'tamamlanınca silinir', () async {
      final session = c.read(helpSessionProvider.notifier);
      await session.start(HelpType.findEntrance, note: 'Girişi bulamıyorum');
      final id = c.read(helpSessionProvider).request!.id;
      final local = c.read(localBackendProvider);
      expect(local.helpRequests[id]!.status, HelpStatus.open);
      expect(local.helpRequests[id]!.areaLabel, endsWith('civarı'));
      expect(
        local.helpLocations[id],
        isNull,
        reason: 'Kabul edilmeden kesin konum yazılmaz',
      );
      await pumpEventQueue();
      expect(
        speech.spoken.last,
        helpStageAnnouncement(HelpStage.nearby, demo: true),
      );

      final volunteer = local.helpRequests[id]!.targetUids.first;
      await c.read(helpServiceProvider).accept(id, volunteer);
      await pumpEventQueue();
      expect(c.read(helpSessionProvider).request!.status, HelpStatus.accepted);
      expect(c.read(helpSessionProvider).sharingLocation, isTrue);
      final shared = local.helpLocations[id]!;
      expect(shared.volunteerUid, volunteer);
      expect(shared.latitude, square.latitude);
      // Demo modu: gerçek kabul izlenimi verilmez.
      expect(
        speech.spoken.last,
        helpStatusMessage(HelpStatus.accepted, demo: true),
      );

      await session.complete();
      await pumpEventQueue();
      expect(local.helpLocations[id], isNull);
      expect(local.helpRequests[id]!.status, HelpStatus.completed);
      expect(c.read(helpSessionProvider).sharingLocation, isFalse);
    });

    test('iptal edilince konum silinir', () async {
      final session = c.read(helpSessionProvider.notifier);
      await session.start(HelpType.guidance);
      final request = c.read(helpSessionProvider).request!;
      final id = request.id;
      await c.read(helpServiceProvider).accept(id, request.targetUids.first);
      await pumpEventQueue();
      expect(c.read(localBackendProvider).helpLocations[id], isNotNull);
      await session.cancel();
      await pumpEventQueue();
      expect(c.read(localBackendProvider).helpLocations[id], isNull);
      expect(
        speech.spoken.last,
        helpStatusMessage(HelpStatus.cancelled, demo: true),
      );
    });

    test('gönüllü bulunamazsa süresi dolar; "yolda" denmez', () async {
      config = const HelpEscalationConfig(
        nearbyStageDuration: Duration(milliseconds: 10),
        allStageDuration: Duration(milliseconds: 20),
        requestTimeout: Duration(milliseconds: 50),
      );

      await c.read(helpSessionProvider.notifier).start(HelpType.other);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await pumpEventQueue();
      expect(c.read(helpSessionProvider).request!.status, HelpStatus.expired);
      expect(
        speech.spoken.last,
        helpStatusMessage(HelpStatus.expired, demo: true),
      );
      expect(speech.spoken.join(' ').toLowerCase(), isNot(contains('yolda')));
    });
  });
}
