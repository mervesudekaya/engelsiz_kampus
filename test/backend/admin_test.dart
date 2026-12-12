import 'package:engelsiz_kampus/backend/admin/demo_samples.dart';
import 'package:engelsiz_kampus/backend/admin/volunteer_directory.dart';
import 'package:engelsiz_kampus/backend/auth/access_policy.dart';
import 'package:engelsiz_kampus/backend/auth/auth_service.dart';
import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/help/help_service.dart';
import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/backend/models/obstacle_report.dart';
import 'package:engelsiz_kampus/backend/reports/report_repository.dart';
import 'package:engelsiz_kampus/features/admin/admin_common.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

HelpRequest request(
  String id, {
  HelpStage stage = HelpStage.staff,
  HelpStatus status = HelpStatus.open,
  String? acceptedBy,
}) => HelpRequest(
  id: id,
  requesterUid: 'ogrenci',
  type: HelpType.lost,
  status: status,
  areaLabel: 'Merkez Meydan civarı',
  createdAt: DateTime(2026, 12, 12, 10),
  stage: stage,
  acceptedBy: acceptedBy,
);

ObstacleReport report(String id) => ObstacleReport(
  id: id,
  reporterUid: 'u',
  category: ReportCategory.excavation,
  createdAt: DateTime(2026, 12, 12, 9),
  edgeId: 'e04',
  edgeLabel: 'Merkez Meydan – Rampa Başı',
);

void main() {
  group('"İlgileniyorum" (personel talebi üstlenir)', () {
    late FakeFirebaseFirestore db;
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
        () => FirebaseHelpService(db = FakeFirebaseFirestore()),
      ),
    ]) {
      group(name, () {
        Future<HelpRequest> read(HelpService help, String id) async {
          if (help is FirebaseHelpService) {
            final snap = await db.doc('help_requests/$id').get();
            return HelpRequest.fromFirestore(id, snap.data()!);
          }
          return (await help.watch(id).first)!;
        }

        test('birime düşen talep üstlenilir; personel kabul eden olarak '
            'kaydedilir', () async {
          final HelpService help = make();
          await help.create(request('h1'));
          expect(
            await help.claimForStaff('h1', 'yonetici'),
            AcceptOutcome.accepted,
          );
          final r = await read(help, 'h1');
          expect(r.status, HelpStatus.accepted);
          expect(r.acceptedBy, 'yonetici');
          expect(r.acceptedAt, isNotNull);
          expect(r.claimedByStaff, isTrue);
          expect(r.volunteerName, staffClaimName);
          // İkinci kez (başka personel) üstlenemez.
          expect(
            await help.claimForStaff('h1', 'yonetici-2'),
            AcceptOutcome.alreadyTaken,
          );
        });

        test('birime düşmemiş talep "birim" olarak üstlenilmez', () async {
          final HelpService help = make();
          await help.create(request('h1', stage: HelpStage.nearby));
          await help.create(request('h2', stage: HelpStage.all));
          expect(
            await help.claimForStaff('h1', 'yonetici'),
            AcceptOutcome.notOffered,
          );
          expect(
            await help.claimForStaff('h2', 'yonetici'),
            AcceptOutcome.notOffered,
          );
          expect(
            await help.claimForStaff('yok', 'yonetici'),
            AcceptOutcome.notFound,
          );
        });

        test('personel talebi bırakırsa "birim" işareti silinir', () async {
          final HelpService help = make();
          await help.create(request('h1'));
          await help.claimForStaff('h1', 'yonetici');
          await help.release('h1', 'yonetici');
          final r = await read(help, 'h1');
          expect(r.status, HelpStatus.open);
          expect(r.claimedByStaff, isFalse);
          expect(r.volunteerName, isNull);
        });

        test('yönetici listesi tüm durumlardaki talepleri verir', () async {
          final HelpService help = make();
          await help.create(request('h1'));
          await help.create(
            request(
              'h2',
              stage: HelpStage.all,
              status: HelpStatus.completed,
              acceptedBy: 'v',
            ),
          );
          final all = await help
              .watchForStaff(since: DateTime(2026, 12, 1))
              .first;
          expect(all.map((r) => r.id), ['h1', 'h2']);
          expect(
            await help.watchForStaff(since: DateTime(2026, 12, 13)).first,
            isEmpty,
          );
        });
      });
    }
  });

  group('Talep listeleri', () {
    test('birime düşen, bekleyen, kabul edilen, tamamlanan ayrılır', () {
      final groups = StaffRequestGroups.of([
        request('u1'),
        request('w1', stage: HelpStage.nearby),
        request('w2', stage: HelpStage.all),
        request('a1', status: HelpStatus.accepted, acceptedBy: 'v1'),
        request('c1', status: HelpStatus.completed, acceptedBy: 'v1'),
        request('c2', status: HelpStatus.completed, acceptedBy: 'v2'),
        request('x1', status: HelpStatus.cancelled),
      ]);
      expect(groups.unanswered.map((r) => r.id), ['u1']);
      expect(groups.waiting.map((r) => r.id), ['w1', 'w2']);
      expect(groups.accepted.map((r) => r.id), ['a1']);
      expect(groups.completed.map((r) => r.id), ['c2', 'c1']);
      expect(
        completedHelpCount([
          request('c1', status: HelpStatus.completed, acceptedBy: 'v1'),
          request('c2', status: HelpStatus.completed, acceptedBy: 'v1'),
          request('a1', status: HelpStatus.accepted, acceptedBy: 'v1'),
        ], 'v1'),
        2,
      );
    });

    test('bekleme süresi metni', () {
      final now = DateTime(2026, 12, 12, 12);
      expect(
        waitingFor(now.subtract(const Duration(minutes: 6)), now: now),
        '6 dakikadır bekliyor',
      );
      expect(
        waitingFor(now.subtract(const Duration(hours: 3)), now: now),
        '3 saattir bekliyor',
      );
      expect(
        waitingFor(now.subtract(const Duration(days: 2)), now: now),
        '2 gündür bekliyor',
      );
    });
  });

  group('Engel kararı kaydedilir', () {
    for (final (name, make) in [
      (
        'yerel (demo)',
        () {
          final local = LocalBackend();
          return (
            LocalReportRepository(
              reports: local.reports,
              obstacles: local.obstacles,
            ),
            null as FakeFirebaseFirestore?,
          );
        },
      ),
      (
        'Firebase (sahte Firestore)',
        () {
          final db = FakeFirebaseFirestore();
          return (FirebaseReportRepository(db), db);
        },
      ),
    ]) {
      group(name, () {
        Future<ObstacleReport> read(
          ReportRepository repo,
          FakeFirebaseFirestore? db,
          String id,
        ) async {
          if (db != null) {
            final snap = await db.doc('reports/$id').get();
            return ObstacleReport.fromFirestore(id, snap.data()!);
          }
          return (repo as LocalReportRepository).reports[id]!;
        }

        test('onay: kim onayladı, açıklama ve bitiş tarihi', () async {
          final (repo, db) = make();
          await repo.submit(report('r1'));
          await repo.approve(
            report('r1'),
            adminUid: 'yonetici',
            reviewerName: 'Birim Personeli',
            duration: const Duration(days: 7),
            closesEdge: true,
            note: '  Kazı bir hafta sürecek.  ',
          );
          final r = await read(repo, db, 'r1');
          expect(r.status, ReportStatus.approved);
          expect(r.reviewedBy, 'yonetici');
          expect(r.reviewerName, 'Birim Personeli');
          expect(r.reviewNote, 'Kazı bir hafta sürecek.');
          expect(r.reviewedAt, isNotNull);
          expect(r.expiresAt!.difference(r.reviewedAt!).inDays, 7);
          expect(r.closesEdge, isTrue);
          final reviewed = await repo
              .watchReviewed(
                since: DateTime.now().subtract(const Duration(days: 1)),
              )
              .first;
          expect(reviewed.single.reviewerName, 'Birim Personeli');
        });

        test('ret: kim reddetti ve açıklama; boş açıklama yazılmaz', () async {
          final (repo, db) = make();
          await repo.submit(report('r1'));
          await repo.submit(report('r2'));
          await repo.reject(
            report('r1'),
            adminUid: 'yonetici',
            reviewerName: 'Birim Personeli',
            note: 'Yerinde kontrol edildi, engel yok.',
          );
          await repo.reject(report('r2'), adminUid: 'yonetici', note: '   ');
          final r1 = await read(repo, db, 'r1');
          expect(r1.status, ReportStatus.rejected);
          expect(r1.reviewedBy, 'yonetici');
          expect(r1.reviewNote, 'Yerinde kontrol edildi, engel yok.');
          final r2 = await read(repo, db, 'r2');
          expect(r2.reviewNote, isNull);
          expect(r2.reviewerName, isNull);
        });
      });
    }

    test('açıklama kırpılır ve 300 karakterle sınırlanır', () {
      expect(cleanReviewNote(null), isNull);
      expect(cleanReviewNote('  '), isNull);
      expect(cleanReviewNote(' a '), 'a');
      expect(cleanReviewNote('x' * 400)!.length, 300);
    });
  });

  group('Gönüllüler', () {
    test('Firebase: yalnızca gönüllü rolü listelenir; pasife alma kimin '
        'aldığını kaydeder ve müsaitliği kapatır', () async {
      final db = FakeFirebaseFirestore();
      await db.doc('users/v1').set({
        'role': 'volunteer',
        'displayName': 'Ayşe',
        'email': 'ayse@ogr.kastamonu.edu.tr',
        'emailVerified': true,
        'isAvailable': true,
      });
      await db.doc('users/v2').set({
        'role': 'volunteer',
        'email': 'bora@ogr.kastamonu.edu.tr',
      });
      await db.doc('users/u1').set({'role': 'user'});
      await db.doc('users/a1').set({'role': 'admin'});
      final dir = FirebaseVolunteerDirectory(
        db,
        now: () => DateTime(2026, 12, 12, 11),
      );
      final list = await dir.watchVolunteers().first;
      expect(list.map((v) => v.uid), ['v1', 'v2']);
      expect(list.first.emailVerified, isTrue);
      expect(list.last.emailVerified, isFalse);

      await dir.setSuspended('v1', true, adminUid: 'a1');
      final user = (await db.doc('users/v1').get()).data()!;
      expect(user['suspended'], isTrue);
      expect(user['suspendedBy'], 'a1');
      expect(user['isAvailable'], isFalse);
      expect(user['role'], 'volunteer');
      final presence = (await db.doc('volunteer_presence/v1').get()).data()!;
      expect(presence['available'], isFalse);

      await dir.setSuspended('v1', false, adminUid: 'a1');
      expect((await db.doc('users/v1').get()).data()!['suspended'], isFalse);
    });

    test('demo: pasif gönüllü müsait sayılmaz ve panele giremez', () async {
      final auth = DemoAuthService()
        ..simulatedVolunteers = (() => demoSimulatedVolunteers);
      final dir = DemoVolunteerDirectory(
        auth: auth,
        simulated: () => demoSimulatedVolunteers,
      );
      auth.switchRole(UserRole.volunteer);
      await auth.setAvailable(true);
      expect(volunteerAccess(auth.currentUser), isNull);

      await dir.setSuspended('demo-gonullu', true, adminUid: 'demo-yonetici');
      await dir.setSuspended('demo-sim-1', true, adminUid: 'demo-yonetici');
      expect(auth.currentUser.suspended, isTrue);
      expect(auth.currentUser.isAvailable, isFalse);
      expect(volunteerAccess(auth.currentUser), AccessDenial.suspended);
      final available = {
        for (final v in await auth.availableVolunteers()) v.uid,
      };
      expect(available, isNot(contains('demo-gonullu')));
      expect(available, isNot(contains('demo-sim-1')));
      expect(available, contains('demo-sim-2'));

      final list = await dir.watchVolunteers().first;
      final me = list.singleWhere((v) => v.uid == 'demo-gonullu');
      expect(me.suspended, isTrue);
      expect(me.suspendedBy, 'demo-yonetici');
      expect(list.where((v) => !v.emailVerified), isNotEmpty);

      await dir.setSuspended('demo-gonullu', false, adminUid: 'demo-yonetici');
      expect(volunteerAccess(auth.currentUser), isNull);
    });

    test(
      'pasiflik yönetici erişimini değiştirmez; gönüllü için ayrı neden',
      () {
        const staff = AppUser(
          uid: 'a',
          role: UserRole.admin,
          isAnonymous: false,
          email: 'a@kastamonu.edu.tr',
          emailVerified: true,
        );
        expect(adminAccess(staff), isNull);
        const volunteer = AppUser(
          uid: 'v',
          role: UserRole.volunteer,
          isAnonymous: false,
          email: 'v@ogr.kastamonu.edu.tr',
          emailVerified: true,
          suspended: true,
        );
        expect(volunteerAccess(volunteer), AccessDenial.suspended);
        expect(adminAccess(volunteer), AccessDenial.wrongDomain);
        expect(canRequestHelp(volunteer), isTrue);
      },
    );
  });

  test(
    'demo örnekleri bir kez yüklenir ve "Demo örnek" olarak işaretlidir',
    () {
      final local = LocalBackend();
      seedDemoSamples(local);
      seedDemoSamples(local);
      final groups = StaffRequestGroups.of(local.helpRequests.values.toList());
      expect(groups.unanswered, hasLength(1));
      expect(groups.waiting, hasLength(1));
      expect(groups.accepted, hasLength(1));
      expect(groups.completed, hasLength(2));
      expect(
        local.reports.values.where((r) => r.status.name == 'pending'),
        hasLength(2),
      );
      expect(local.obstacles.values, hasLength(1));
      expect(
        [...local.helpRequests.values.map((r) => r.id)].every(isDemoSample),
        isTrue,
      );
    },
  );
}
