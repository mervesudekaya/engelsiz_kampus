import 'package:engelsiz_kampus/backend/auth/access_policy.dart';
import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/help/help_escalation.dart';
import 'package:engelsiz_kampus/backend/help/help_service.dart';
import 'package:engelsiz_kampus/backend/help/help_session.dart';
import 'package:engelsiz_kampus/backend/help/staff_notifier.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/config/support_config.dart';
import 'package:engelsiz_kampus/core/data/campus_graph_provider.dart';
import 'package:engelsiz_kampus/core/services/service_providers.dart';
import 'package:engelsiz_kampus/core/settings/app_settings.dart';
import 'package:engelsiz_kampus/guidance/haptic_service.dart';
import 'package:engelsiz_kampus/guidance/tts_service.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart' show demoGraphJson;

const square = GeoPoint(39.90120, 32.86040); // Merkez Meydan

/// Merkez Meydan'a uzaklık sırasıyla: a (en yakın) ... e (en uzak).
const volunteers = [
  VolunteerPresence(
    uid: 'e',
    approxLatitude: 39.9040,
    approxLongitude: 32.8640,
  ),
  VolunteerPresence(
    uid: 'b',
    approxLatitude: 39.9014,
    approxLongitude: 32.8604,
  ),
  VolunteerPresence(
    uid: 'a',
    approxLatitude: 39.9012,
    approxLongitude: 32.8605,
  ),
  VolunteerPresence(
    uid: 'd',
    approxLatitude: 39.9030,
    approxLongitude: 32.8620,
  ),
  VolunteerPresence(
    uid: 'c',
    approxLatitude: 39.9020,
    approxLongitude: 32.8610,
  ),
];

const config = HelpEscalationConfig(
  nearbyCount: 3,
  nearbyStageDuration: Duration(seconds: 60),
  allStageDuration: Duration(seconds: 60),
  requestTimeout: Duration(minutes: 10),
);

HelpRequest openRequest(
  String id, {
  HelpStage stage = HelpStage.all,
  List<String> targets = const [],
}) => HelpRequest(
  id: id,
  requesterUid: 'ogrenci',
  type: HelpType.lost,
  status: HelpStatus.open,
  areaLabel: 'Merkez Meydan civarı',
  createdAt: DateTime(2026, 12, 12, 10),
  stage: stage,
  targetUids: targets,
);

/// Son oluşturulan sahte Firestore. Sahte Firestore aynı sorgu ikinci kez
/// dinlenince eski anlık görüntüyü verebiliyor; bu yüzden Firebase
/// varyantında güncel durum doğrudan okunur.
FakeFirebaseFirestore? fakeDb;

Future<HelpRequest?> current(HelpService help, String id) async {
  if (help is! FirebaseHelpService) return help.watch(id).first;
  final snap = await fakeDb!.doc('help_requests/$id').get();
  return snap.exists ? HelpRequest.fromFirestore(id, snap.data()!) : null;
}

Future<bool> hasLocation(HelpService help, String id) async {
  if (help is! FirebaseHelpService) {
    return await help.watchLocation(id).first != null;
  }
  return (await fakeDb!.doc('help_locations/$id').get()).exists;
}

Future<List<String>> acceptedBy(HelpService help, String uid) async {
  if (help is! FirebaseHelpService) {
    return [for (final r in await help.watchAcceptedBy(uid).first) r.id];
  }
  final q = await fakeDb!
      .collection('help_requests')
      .where('acceptedBy', isEqualTo: uid)
      .where('status', isEqualTo: 'accepted')
      .get();
  return [for (final d in q.docs) d.id];
}

void main() {
  group('En yakın gönüllüler', () {
    test('uzaklığa göre sıralanır; konumu bilinmeyen sona; dışlananlar '
        'atlanır', () {
      final ranked = rankVolunteers(
        [...volunteers, const VolunteerPresence(uid: 'konumsuz')],
        latitude: square.latitude,
        longitude: square.longitude,
        exclude: {'d'},
      );
      expect(ranked, ['a', 'b', 'c', 'e', 'konumsuz']);
    });

    test('gönüllü konumu ~50 metreye yuvarlanır', () {
      expect(roundForPresence(39.90123), 39.9010);
      expect(roundForPresence(32.86049), 32.8605);
    });
  });

  group('Kademeli destek (talep sahibi oturumu)', () {
    late SharedPreferences prefs;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    /// fakeAsync içinde: talep sahibi öğrenci olarak girer ve talep açar.
    ({
      ProviderContainer c,
      FakeSpeechEngine speech,
      SimulatedStaffNotifier staff,
    })
    open(FakeAsync async, {List<VolunteerPresence> available = volunteers}) {
      final speech = FakeSpeechEngine();
      final staff = SimulatedStaffNotifier();
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          campusGraphJsonProvider.overrideWith((ref) async => demoGraphJson),
          locationServiceProvider.overrideWithValue(
            SimulatedLocationService(initialFix: fixAt(square)),
          ),
          ttsServiceProvider.overrideWithValue(TtsService(speech)),
          hapticServiceProvider.overrideWithValue(
            HapticService(FakeVibrator()),
          ),
          helpEscalationConfigProvider.overrideWithValue(config),
          demoSimulatedVolunteersProvider.overrideWithValue(available),
          staffNotifierProvider.overrideWithValue(staff),
        ],
      );
      addTearDown(c.dispose);
      c.listen(helpSessionProvider, (_, _) {});
      c.read(campusGraphProvider.future);
      async.flushMicrotasks();
      c
          .read(authServiceProvider)
          .signInWithEmail(
            '123456789@ogr.kastamonu.edu.tr',
            'sifre123',
            kind: AccountKind.student,
          );
      async.flushMicrotasks();
      c.read(helpSessionProvider.notifier).start(HelpType.lost);
      async.flushMicrotasks();
      return (c: c, speech: speech, staff: staff);
    }

    HelpRequest current(ProviderContainer c) =>
        c.read(helpSessionProvider).request!;

    test('kimse kabul etmezse: en yakın 3 gönüllü -> 60 sn sonra tüm '
        'gönüllüler -> 60 sn sonra Engelli Öğrenci Birimi; her aşama sesli '
        'söylenir', () {
      fakeAsync((async) {
        final (:c, :speech, :staff) = open(async);

        expect(current(c).stage, HelpStage.nearby);
        expect(current(c).targetUids, ['a', 'b', 'c']);
        expect(
          speech.spoken.last,
          helpStageAnnouncement(HelpStage.nearby, demo: true),
        );

        async.elapse(const Duration(seconds: 59));
        expect(current(c).stage, HelpStage.nearby);

        async.elapse(const Duration(seconds: 2));
        expect(current(c).stage, HelpStage.all);
        expect(
          speech.spoken.last,
          startsWith(
            'Demo: Yakındaki gönüllülere sorduk, şimdi tüm gönüllülere '
            'soruyoruz.',
          ),
        );
        // Artık yakında olmayan gönüllü de görür.
        expect(current(c).isOfferedTo('e'), isTrue);
        expect(staff.alerts, isEmpty);

        async.elapse(const Duration(seconds: 60));
        expect(current(c).stage, HelpStage.staff);
        expect(current(c).staffNotifiedAt, isNotNull);
        expect(staff.alerts.single.requestId, current(c).id);
        expect(staff.alerts.single.areaLabel, endsWith('civarı'));
        final last = speech.spoken.last;
        expect(last, contains(SupportConfig.disabilityUnitName));
        expect(last, contains('Demo'));
        expect(last, contains('Güvenliği Ara'));
        // Talep gönüllülere açık kalır.
        expect(current(c).status, HelpStatus.open);
        expect(current(c).isOfferedTo('a'), isTrue);

        async.elapse(config.requestTimeout);
        expect(current(c).status, HelpStatus.expired);
        expect(staff.alerts, hasLength(1));
        expect(speech.spoken.join(' ').toLowerCase(), isNot(contains('yolda')));
      });
    });

    test('hiç müsait gönüllü yoksa birime hemen haber verilir', () {
      fakeAsync((async) {
        final (:c, :speech, :staff) = open(async, available: const []);
        expect(current(c).stage, HelpStage.staff);
        expect(staff.alerts, hasLength(1));
        expect(
          speech.spoken.last,
          startsWith('Demo: Şu an müsait gönüllü yok.'),
        );
        async.elapse(const Duration(minutes: 3));
        expect(staff.alerts, hasLength(1), reason: 'bir kez haber verilir');
      });
    });

    test('"Şu an müsait değilim": talep sıradaki en yakın gönüllüye geçer; '
        'sorulacak kimse kalmazsa hemen sonraki aşama', () {
      fakeAsync((async) {
        final (:c, :speech, :staff) = open(async);
        final help = c.read(helpServiceProvider);
        final id = current(c).id;

        help.decline(id, 'a');
        async.flushMicrotasks();
        expect(current(c).targetUids, ['a', 'b', 'c', 'd']);
        expect(current(c).isOfferedTo('a'), isFalse);
        expect(current(c).isOfferedTo('d'), isTrue);
        expect(
          speech.spoken,
          contains(helpNextVolunteerAnnouncement(demo: true)),
        );

        for (final uid in ['b', 'c', 'd']) {
          help.decline(id, uid);
          async.flushMicrotasks();
        }
        expect(current(c).targetUids, ['a', 'b', 'c', 'd', 'e']);
        help.decline(id, 'e');
        async.flushMicrotasks();
        // Herkes reddetti: süre beklenmeden birime.
        expect(current(c).stage, HelpStage.staff);
        expect(staff.alerts, hasLength(1));
      });
    });

    test('tüm gönüllüler aşamasında herkes reddederse birime hemen haber '
        'verilir', () {
      fakeAsync((async) {
        final (:c, staff: staff, speech: _) = open(async);
        async.elapse(const Duration(seconds: 61));
        expect(current(c).stage, HelpStage.all);
        final help = c.read(helpServiceProvider);
        for (final v in volunteers) {
          help.decline(current(c).id, v.uid);
          async.flushMicrotasks();
        }
        expect(current(c).stage, HelpStage.staff);
        expect(staff.alerts, hasLength(1));
      });
    });

    test('kabul edilince aşamalar durur, birime haber gitmez', () {
      fakeAsync((async) {
        final (:c, :staff, speech: _) = open(async);
        c.read(helpServiceProvider).accept(current(c).id, 'b');
        async.flushMicrotasks();
        expect(current(c).status, HelpStatus.accepted);
        async.elapse(const Duration(minutes: 5));
        expect(current(c).stage, HelpStage.nearby);
        expect(staff.alerts, isEmpty);
      });
    });

    test('iki gönüllü aynı anda kabul eder: yalnızca biri alır', () {
      fakeAsync((async) {
        final (:c, staff: _, speech: _) = open(async);
        final help = c.read(helpServiceProvider);
        final id = current(c).id;
        final outcomes = <AcceptOutcome>[];
        Future.wait([
          help.accept(id, 'a', volunteerName: 'Ayşe'),
          help.accept(id, 'b', volunteerName: 'Burak'),
        ]).then(outcomes.addAll);
        async.flushMicrotasks();
        expect(
          outcomes,
          unorderedEquals([AcceptOutcome.accepted, AcceptOutcome.alreadyTaken]),
        );
        expect(current(c).acceptedBy, 'a');
      });
    });
  });

  group('Kabul kuralları', () {
    for (final (name, make) in [
      (
        'yerel (demo)',
        () => LocalHelpService(
          requests: LocalBackend().helpRequests,
          locations: LocalBackend().helpLocations,
        ),
      ),
      (
        'Firebase (sahte Firestore)',
        () => FirebaseHelpService(fakeDb = FakeFirebaseFirestore()),
      ),
    ]) {
      group(name, () {
        test('iki gönüllü aynı anda kabul ederse yalnızca biri alır', () async {
          final HelpService help = make();
          await help.create(openRequest('h1'));
          // Sahte Firestore eşzamanlı transaction'ları yalıtmaz; orada ikinci
          // kabul sırayla denenir. Gerçek eşzamanlı yarış emulator_test/
          // altında kurallarla sınanır.
          final outcomes = help is FirebaseHelpService
              ? [
                  await help.accept('h1', 'vol1'),
                  await help.accept('h1', 'vol2'),
                ]
              : await Future.wait([
                  help.accept('h1', 'vol1'),
                  help.accept('h1', 'vol2'),
                ]);
          expect(outcomes, [
            AcceptOutcome.accepted,
            AcceptOutcome.alreadyTaken,
          ]);
          expect((await help.watch('h1').first)!.acceptedBy, 'vol1');
        });

        test('yakın aşamasında yalnızca sorulan gönüllüler görür ve kabul '
            'eder', () async {
          final HelpService help = make();
          await help.create(
            openRequest('h1', stage: HelpStage.nearby, targets: ['a', 'b']),
          );
          expect(await help.watchOfferedTo('z').first, isEmpty);
          expect((await help.watchOfferedTo('a').first).single.id, 'h1');
          expect(await help.accept('h1', 'z'), AcceptOutcome.notOffered);
          expect(await help.accept('h1', 'a'), AcceptOutcome.accepted);
        });

        test(
          '"müsait değilim" diyen bir daha görmez ve kabul edemez',
          () async {
            final HelpService help = make();
            await help.create(openRequest('h1'));
            await help.decline('h1', 'vol1');
            await help.decline('h1', 'vol1');
            expect(await help.watchOfferedTo('vol1').first, isEmpty);
            expect((await help.watchOfferedTo('vol2').first).single.id, 'h1');
            expect(await help.accept('h1', 'vol1'), AcceptOutcome.notOffered);
            final saved = await help.watch('h1').first;
            expect(saved!.declinedBy, ['vol1']);
          },
        );

        Future<HelpService> acceptedWithLocation() async {
          final HelpService help = make();
          await help.create(openRequest('h1'));
          await help.accept('h1', 'vol1', volunteerName: 'Ayşe', etaMinutes: 3);
          await help.shareLocation(
            HelpLocation(
              requestId: 'h1',
              requesterUid: 'ogrenci',
              volunteerUid: 'vol1',
              latitude: 41.42,
              longitude: 33.77,
              updatedAt: DateTime(2026, 12, 12, 10, 1),
            ),
          );
          return help;
        }

        test(
          '"Talebi bırak": talep sıraya döner, gönüllünün adı ve süresi '
          'silinir, konum hemen gizlenir, aynı gönüllüye tekrar sorulmaz',
          () async {
            final help = await acceptedWithLocation();
            await help.markDeparted('h1', 'vol1');
            // Başkası bırakamaz.
            await help.release('h1', 'vol2');
            expect((await current(help, 'h1'))!.acceptedBy, 'vol1');
            expect(await hasLocation(help, 'h1'), isTrue);

            await help.release('h1', 'vol1');
            final r = (await current(help, 'h1'))!;
            expect(r.status, HelpStatus.open);
            expect(r.acceptedBy, isNull);
            expect(r.acceptedAt, isNull);
            expect(r.volunteerName, isNull);
            expect(r.etaMinutes, isNull);
            expect(r.departedAt, isNull);
            expect(r.declinedBy, ['vol1']);
            expect(await hasLocation(help, 'h1'), isFalse);
            expect(await acceptedBy(help, 'vol1'), isEmpty);
            expect(await help.watchOfferedTo('vol1').first, isEmpty);
            expect((await help.watchOfferedTo('vol2').first).single.id, 'h1');
            expect(await help.accept('h1', 'vol1'), AcceptOutcome.notOffered);
            expect(await help.accept('h1', 'vol2'), AcceptOutcome.accepted);
          },
        );

        for (final status in [HelpStatus.completed, HelpStatus.cancelled]) {
          test(
            'yardım ${status.name}: öğrencinin konumu gönüllüden gizlenir',
            () async {
              final help = await acceptedWithLocation();
              expect(await acceptedBy(help, 'vol1'), ['h1']);
              await help.finish('h1', status);
              expect(await hasLocation(help, 'h1'), isFalse);
              expect(await acceptedBy(help, 'vol1'), isEmpty);
            },
          );
        }

        test('başkasının talebi görünmez: kabul edilen talep diğer '
            'gönüllülerin listesinden düşer', () async {
          final HelpService help = make();
          await help.create(openRequest('h1'));
          await help.create(
            openRequest('h2', stage: HelpStage.nearby, targets: ['vol1']),
          );
          // (Her sorgu bir kez dinlenir: sahte Firestore tekrarında eski
          // görüntüyü verebilir.)
          expect((await help.watchOfferedTo('vol3').first).map((r) => r.id), [
            'h1',
          ]);
          await help.accept('h1', 'vol1');
          expect(await help.watchOfferedTo('vol2').first, isEmpty);
          expect(await acceptedBy(help, 'vol2'), isEmpty);
          expect(await acceptedBy(help, 'vol1'), ['h1']);
        });

        test(
          '"yola çıktı" / "vardı" yalnızca kabul eden gönüllüden, bir kez',
          () async {
            final help = await acceptedWithLocation();
            await help.markDeparted('h1', 'vol2');
            await help.markArrived('h1', 'vol2');
            var r = (await current(help, 'h1'))!;
            expect(r.departedAt, isNull);
            expect(r.arrivedAt, isNull);
            await help.markDeparted('h1', 'vol1');
            r = (await current(help, 'h1'))!;
            final departed = r.departedAt;
            expect(departed, isNotNull);
            await help.markDeparted('h1', 'vol1');
            await help.markArrived('h1', 'vol1');
            r = (await current(help, 'h1'))!;
            expect(r.departedAt, departed);
            expect(r.arrivedAt, isNotNull);
          },
        );

        test('kabul edilen talebin aşaması değişmez', () async {
          final HelpService help = make();
          await help.create(openRequest('h1', stage: HelpStage.all));
          await help.accept('h1', 'vol1');
          await help.updateStage('h1', stage: HelpStage.staff);
          expect((await help.watch('h1').first)!.stage, HelpStage.all);
        });
      });
    }
  });

  test('Firestore\'a aşama alanları yazılır, geri okunur; eski belge herkese '
      'açık sayılır', () {
    final r = openRequest(
      'h1',
      stage: HelpStage.nearby,
      targets: ['a'],
    ).copyWith(declinedBy: ['b']);
    final back = HelpRequest.fromFirestore('h1', r.toFirestore());
    expect(back.stage, HelpStage.nearby);
    expect(back.targetUids, ['a']);
    expect(back.declinedBy, ['b']);
    final old = HelpRequest.fromFirestore('h2', {
      'requesterUid': 'u',
      'type': 'lost',
      'status': 'open',
    });
    expect(old.stage, HelpStage.all);
    expect(old.isOfferedTo('herkes'), isTrue);
  });
}
