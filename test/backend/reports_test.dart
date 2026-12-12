import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/models/obstacle_report.dart';
import 'package:engelsiz_kampus/backend/reports/report_outbox.dart';
import 'package:engelsiz_kampus/backend/reports/report_repository.dart';
import 'package:engelsiz_kampus/core/data/campus_graph_provider.dart';
import 'package:engelsiz_kampus/core/settings/app_settings.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/pump_app.dart' show demoGraphJson;

ObstacleReport report(
  String id, {
  ReportCategory category = ReportCategory.roadClosure,
  String? edgeId = 'e04',
  String reporter = 'demo-kullanici',
}) => ObstacleReport(
  id: id,
  reporterUid: reporter,
  category: category,
  description: 'Kazı var',
  latitude: 39.9012,
  longitude: 32.8604,
  accuracyMeters: 6,
  edgeId: edgeId,
  edgeLabel: edgeId == null ? null : 'Merkez Meydan – Rampa Başı',
  createdAt: DateTime(2026, 12, 4, 10),
);

Future<ProviderContainer> container({
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
      campusGraphJsonProvider.overrideWith((ref) async => demoGraphJson),
    ],
  );
  addTearDown(c.dispose);
  await c.read(campusGraphProvider.future);
  // Akış sağlayıcıları dinlenmeden değer üretmez.
  c.listen(closedEdgeIdsProvider, (_, _) {});
  c.listen(routingGraphProvider, (_, _) {});
  return c;
}

void main() {
  group('Model', () {
    test('bildirim Firestore ve yerel kuyruk biçiminde aynen geri okunur', () {
      final r = report('r1');
      final fromJson = ObstacleReport.fromJson(r.toJson());
      expect(fromJson.id, 'r1');
      expect(fromJson.category, ReportCategory.roadClosure);
      expect(fromJson.createdAt, r.createdAt);
      expect(fromJson.edgeId, 'e04');
      expect(fromJson.status, ReportStatus.pending);
      final fromFs = ObstacleReport.fromFirestore('r1', r.toFirestore());
      expect(fromFs.description, 'Kazı var');
      expect(fromFs.accuracyMeters, 6);
    });

    test('bilinmeyen kategori "diğer" olarak okunur', () {
      final r = ObstacleReport.fromFirestore('x', {
        ...report('x').toFirestore(),
        'category': 'uydurma',
      });
      expect(r.category, ReportCategory.other);
    });

    test('süresi dolan engel pasif sayılır', () {
      final o = ActiveObstacle(
        id: 'o',
        edgeId: 'e04',
        category: ReportCategory.excavation,
        approvedBy: 'a',
        createdAt: DateTime(2026, 12, 1),
        expiresAt: DateTime(2026, 12, 4),
      );
      expect(o.isActiveAt(DateTime(2026, 12, 3)), isTrue);
      expect(o.isActiveAt(DateTime(2026, 12, 5)), isFalse);
    });
  });

  group('Bildirim akışı (demo servisleri)', () {
    test('bildirim "pending" kaydedilir ve grafı DEĞİŞTİRMEZ', () async {
      final c = await container();
      final outcome = await c
          .read(reportOutboxProvider.notifier)
          .submit(report('r1'));
      expect(outcome, SubmitOutcome.sent);
      expect(c.read(reportOutboxProvider), isEmpty);
      final local = c.read(localBackendProvider);
      expect(local.reports['r1']!.status, ReportStatus.pending);
      await pumpEventQueue();
      expect(c.read(closedEdgeIdsProvider), isEmpty);
      expect(
        c
            .read(routingGraphProvider)
            .edges
            .firstWhere((e) => e.id == 'e04')
            .isClosed,
        isFalse,
      );
    });

    test('yönetici onaylayınca kenar kapalı sayılır ve rota değişir', () async {
      final c = await container();
      final repo = c.read(reportRepositoryProvider);
      await c.read(reportOutboxProvider.notifier).submit(report('r1'));
      await repo.approve(
        report('r1'),
        adminUid: 'demo-yonetici',
        duration: const Duration(days: 3),
        closesEdge: true,
      );
      await pumpEventQueue();
      expect(c.read(closedEdgeIdsProvider), {'e04'});
      final local = c.read(localBackendProvider);
      expect(local.reports['r1']!.status, ReportStatus.approved);
      expect(local.reports['r1']!.reviewedBy, 'demo-yonetici');
      expect(local.obstacles['r1']!.edgeId, 'e04');

      // Engel kaldırılınca kenar yeniden açılır.
      await repo.deactivateObstacle('r1');
      await pumpEventQueue();
      expect(c.read(closedEdgeIdsProvider), isEmpty);
    });

    test('"tam kapanma" değilse onaylansa da graf değişmez', () async {
      final c = await container();
      final r = report('r2', category: ReportCategory.damagedSidewalk);
      await c.read(reportOutboxProvider.notifier).submit(r);
      await c
          .read(reportRepositoryProvider)
          .approve(
            r,
            adminUid: 'demo-yonetici',
            duration: const Duration(days: 1),
            closesEdge: false,
          );
      await pumpEventQueue();
      expect(
        c.read(localBackendProvider).reports['r2']!.status,
        ReportStatus.approved,
      );
      expect(c.read(closedEdgeIdsProvider), isEmpty);
    });

    test('reddedilen bildirim grafı etkilemez', () async {
      final c = await container();
      await c.read(reportOutboxProvider.notifier).submit(report('r1'));
      await c
          .read(reportRepositoryProvider)
          .reject(report('r1'), adminUid: 'demo-yonetici');
      await pumpEventQueue();
      expect(
        c.read(localBackendProvider).reports['r1']!.status,
        ReportStatus.rejected,
      );
      expect(c.read(closedEdgeIdsProvider), isEmpty);
    });
  });

  group('Çevrimdışı kuyruk', () {
    test('internet yoksa bildirim kuyrukta kalır ve kalıcıdır', () async {
      final c = await container();
      c.read(demoOfflineProvider.notifier).set(true);
      final outcome = await c
          .read(reportOutboxProvider.notifier)
          .submit(report('r1'));
      expect(outcome, SubmitOutcome.queued);
      expect(c.read(reportOutboxProvider).map((r) => r.id), ['r1']);
      expect(c.read(localBackendProvider).reports['r1'], isNull);
      final saved = c
          .read(sharedPreferencesProvider)
          .getStringList(ReportOutbox.storageKey);
      expect(saved, hasLength(1));
    });

    test(
      'uygulama yeniden açılınca kuyruk geri yüklenir ve gönderilir',
      () async {
        final first = await container();
        first.read(demoOfflineProvider.notifier).set(true);
        await first.read(reportOutboxProvider.notifier).submit(report('r1'));
        final saved = first
            .read(sharedPreferencesProvider)
            .getStringList(ReportOutbox.storageKey)!;

        final second = await container(prefs: {ReportOutbox.storageKey: saved});
        expect(second.read(reportOutboxProvider).single.id, 'r1');
        expect(await second.read(reportOutboxProvider.notifier).retryAll(), 1);
        expect(second.read(reportOutboxProvider), isEmpty);
        expect(second.read(localBackendProvider).reports['r1'], isNotNull);
      },
    );

    test('aynı bildirim iki kez gönderilse de tek kayıt olur', () async {
      final c = await container();
      final outbox = c.read(reportOutboxProvider.notifier);
      await outbox.submit(report('r1'));
      await outbox.submit(report('r1'));
      expect(c.read(localBackendProvider).reports.values, hasLength(1));
    });
  });

  group('Firebase deposu (sahte Firestore)', () {
    test('bildirim reports/{id} altına pending yazılır', () async {
      final db = FakeFirebaseFirestore();
      final repo = FirebaseReportRepository(db);
      await repo.submit(report('r1'));
      final doc = await db.doc('reports/r1').get();
      expect(doc.data()!['status'], 'pending');
      expect(doc.data()!['reporterUid'], 'demo-kullanici');
      expect((await db.collection('active_obstacles').get()).docs, isEmpty);
    });

    test('yeniden denemede bildirim zaten varsa tekrar yazılmaz', () async {
      final db = FakeFirebaseFirestore();
      final repo = FirebaseReportRepository(db);
      await repo.submit(report('r1'));
      await db.doc('reports/r1').update({'description': 'değişmemeli'});
      await repo.submit(report('r1'), retry: true);
      expect(
        (await db.doc('reports/r1').get()).data()!['description'],
        'değişmemeli',
      );
    });

    test(
      'onay, bildirimi ve active_obstacles belgesini birlikte yazar',
      () async {
        final db = FakeFirebaseFirestore();
        final now = DateTime(2026, 12, 4, 12);
        final repo = FirebaseReportRepository(db, now: () => now);
        await repo.submit(report('r1'));
        await repo.approve(
          report('r1'),
          adminUid: 'admin1',
          duration: const Duration(days: 3),
          closesEdge: true,
        );
        final r = (await db.doc('reports/r1').get()).data()!;
        expect(r['status'], 'approved');
        expect(r['reviewedBy'], 'admin1');
        expect(r['closesEdge'], isTrue);
        final obstacles = await repo.watchActiveObstacles().first;
        expect(obstacles.single.edgeId, 'e04');
        expect(obstacles.single.expiresAt, now.add(const Duration(days: 3)));

        final pending = await repo.watchPending().first;
        expect(pending, isEmpty);
      },
    );

    test('yol parçası olmayan bildirim onaylansa da engel yazılmaz', () async {
      final db = FakeFirebaseFirestore();
      final repo = FirebaseReportRepository(db);
      final r = report('r1', edgeId: null);
      await repo.submit(r);
      await repo.approve(
        r,
        adminUid: 'admin1',
        duration: const Duration(days: 3),
        closesEdge: true,
      );
      expect((await db.collection('active_obstacles').get()).docs, isEmpty);
    });
  });
}
