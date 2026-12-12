import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../local/local_store.dart';
import '../models/obstacle_report.dart';

/// Gönderim başarısız (internet yok, sunucu reddetti...).
class ReportSendException implements Exception {
  final String message;

  const ReportSendException(this.message);

  @override
  String toString() => message;
}

/// Engel bildirimleri (reports) ve onaylı engeller (active_obstacles).
abstract class ReportRepository {
  String newId();

  /// Bildirimi "pending" olarak kaydeder. Graf DEĞİŞMEZ; yalnızca yönetici
  /// onayı active_obstacles'a yazar. [retry] true ise önce bildirimin
  /// zaten sunucuya ulaşıp ulaşmadığına bakılır (çift kayıt olmasın).
  Future<void> submit(ObstacleReport report, {bool retry = false});

  /// Yönetici: kontrol bekleyen bildirimler, eskiden yeniye.
  Stream<List<ObstacleReport>> watchPending();

  /// Yönetici: son kararlar (onay / ret), yeniden eskiye. Kimin karar
  /// verdiği ve açıklaması görünür.
  Stream<List<ObstacleReport>> watchReviewed({required DateTime since});

  /// Yönetici onayı. [closesEdge] ve bildirimde kenar varsa engel
  /// active_obstacles'a yazılır ve [duration] sonra kendiliğinden pasifleşir.
  /// Kararı verenin uid'i, adı ([reviewerName]) ve açıklaması ([note])
  /// bildirime kaydedilir.
  Future<void> approve(
    ObstacleReport report, {
    required String adminUid,
    required Duration duration,
    required bool closesEdge,
    String? note,
    String? reviewerName,
  });

  Future<void> reject(
    ObstacleReport report, {
    required String adminUid,
    String? note,
    String? reviewerName,
  });

  /// Tüm kullanıcılar: yönetici onaylı engeller (süresi dolmuşlar dahil;
  /// süre kontrolü [ActiveObstacle.isActiveAt] ile istemcide yapılır).
  Stream<List<ActiveObstacle>> watchActiveObstacles();

  /// Yönetici: engeli süresi dolmadan kaldırır.
  Future<void> deactivateObstacle(String obstacleId);
}

List<ObstacleReport> _sorted(Iterable<ObstacleReport> reports) =>
    reports.toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));

List<ObstacleReport> _newestReviewFirst(Iterable<ObstacleReport> reports) =>
    reports.toList()..sort(
      (a, b) =>
          (b.reviewedAt ?? b.createdAt).compareTo(a.reviewedAt ?? a.createdAt),
    );

/// Açıklama: boşluklar kırpılır, boşsa yazılmaz, en çok 300 karakter.
String? cleanReviewNote(String? note) {
  final t = note?.trim();
  if (t == null || t.isEmpty) return null;
  return t.length > 300 ? t.substring(0, 300) : t;
}

String? _cleanName(String? name) {
  final t = name?.trim();
  if (t == null || t.isEmpty) return null;
  return t.length > 80 ? t.substring(0, 80) : t;
}

ActiveObstacle _obstacleFor(
  ObstacleReport report,
  String adminUid,
  DateTime now,
  Duration duration,
) => ActiveObstacle(
  id: report.id,
  edgeId: report.edgeId!,
  category: report.category,
  edgeLabel: report.edgeLabel,
  approvedBy: adminUid,
  createdAt: now,
  expiresAt: now.add(duration),
);

class FirebaseReportRepository implements ReportRepository {
  final FirebaseFirestore _db;
  final DateTime Function() _now;

  FirebaseReportRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  CollectionReference<Map<String, dynamic>> get _reports =>
      _db.collection('reports');
  CollectionReference<Map<String, dynamic>> get _obstacles =>
      _db.collection('active_obstacles');

  @override
  String newId() => _reports.doc().id;

  Future<bool> _existsOnServer(DocumentReference<Map<String, dynamic>> ref) =>
      ref.get(const GetOptions(source: Source.server)).then((s) => s.exists);

  @override
  Future<void> submit(ObstacleReport report, {bool retry = false}) async {
    final ref = _reports.doc(report.id);
    try {
      // Önceki deneme Firestore'un kendi çevrimdışı kuyruğundan sunucuya
      // ulaşmış olabilir: varsa yeniden yazılmaz (kurallar güncellemeyi
      // zaten reddeder).
      if (retry && await _existsOnServer(ref)) return;
      await ref.set(report.toFirestore());
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' && await _existsOnServer(ref)) return;
      throw ReportSendException('Bildirim gönderilemedi (${e.code}).');
    }
  }

  @override
  Stream<List<ObstacleReport>> watchPending() => _reports
      .where('status', isEqualTo: ReportStatus.pending.name)
      .snapshots()
      .map(
        (s) => _sorted(
          s.docs.map((d) => ObstacleReport.fromFirestore(d.id, d.data())),
        ),
      );

  @override
  Stream<List<ObstacleReport>> watchReviewed({required DateTime since}) =>
      _reports
          .where('reviewedAt', isGreaterThanOrEqualTo: since)
          .snapshots()
          .map(
            (s) => _newestReviewFirst(
              s.docs.map((d) => ObstacleReport.fromFirestore(d.id, d.data())),
            ),
          );

  @override
  Future<void> approve(
    ObstacleReport report, {
    required String adminUid,
    required Duration duration,
    required bool closesEdge,
    String? note,
    String? reviewerName,
  }) async {
    final now = _now();
    final closes = closesEdge && report.edgeId != null;
    final cleanNote = cleanReviewNote(note);
    final name = _cleanName(reviewerName);
    final batch = _db.batch()
      ..update(_reports.doc(report.id), {
        'status': ReportStatus.approved.name,
        'reviewedBy': adminUid,
        'reviewedAt': now,
        'expiresAt': now.add(duration),
        'closesEdge': closes,
        'reviewNote': ?cleanNote,
        'reviewerName': ?name,
      });
    if (closes) {
      batch.set(
        _obstacles.doc(report.id),
        _obstacleFor(report, adminUid, now, duration).toFirestore(),
      );
    }
    await batch.commit();
  }

  @override
  Future<void> reject(
    ObstacleReport report, {
    required String adminUid,
    String? note,
    String? reviewerName,
  }) {
    final cleanNote = cleanReviewNote(note);
    final name = _cleanName(reviewerName);
    return _reports.doc(report.id).update({
      'status': ReportStatus.rejected.name,
      'reviewedBy': adminUid,
      'reviewedAt': _now(),
      'reviewNote': ?cleanNote,
      'reviewerName': ?name,
    });
  }

  @override
  Stream<List<ActiveObstacle>> watchActiveObstacles() => _obstacles
      .where('active', isEqualTo: true)
      .snapshots()
      .map(
        (s) => s.docs
            .map((d) => ActiveObstacle.fromFirestore(d.id, d.data()))
            .toList(),
      );

  @override
  Future<void> deactivateObstacle(String obstacleId) =>
      _obstacles.doc(obstacleId).update({'active': false});
}

/// Demo modu: bildirimler yalnızca bu telefonun belleğinde tutulur,
/// kimseye gönderilmez. [isOffline] true dönerse internet yokmuş gibi
/// davranır (çevrimdışı kuyruğu denemek için).
class LocalReportRepository implements ReportRepository {
  final LocalCollection<ObstacleReport> reports;
  final LocalCollection<ActiveObstacle> obstacles;
  final bool Function() isOffline;
  final DateTime Function() _now;

  LocalReportRepository({
    required this.reports,
    required this.obstacles,
    bool Function()? isOffline,
    DateTime Function()? now,
  }) : isOffline = isOffline ?? (() => false),
       _now = now ?? DateTime.now;

  @override
  String newId() => randomId();

  @override
  Future<void> submit(ObstacleReport report, {bool retry = false}) async {
    if (isOffline()) {
      throw const ReportSendException('İnternet bağlantısı yok (demo).');
    }
    if (reports[report.id] != null) return;
    reports.put(report.id, report);
  }

  @override
  Stream<List<ObstacleReport>> watchPending() => reports.watch(
    (items) =>
        _sorted(items.values.where((r) => r.status == ReportStatus.pending)),
  );

  @override
  Stream<List<ObstacleReport>> watchReviewed({required DateTime since}) =>
      reports.watch(
        (items) => _newestReviewFirst(
          items.values.where(
            (r) => r.reviewedAt != null && !r.reviewedAt!.isBefore(since),
          ),
        ),
      );

  @override
  Future<void> approve(
    ObstacleReport report, {
    required String adminUid,
    required Duration duration,
    required bool closesEdge,
    String? note,
    String? reviewerName,
  }) async {
    final now = _now();
    final closes = closesEdge && report.edgeId != null;
    reports.put(
      report.id,
      report.reviewed(
        status: ReportStatus.approved,
        reviewerUid: adminUid,
        at: now,
        expiresAt: now.add(duration),
        closesEdge: closes,
        note: cleanReviewNote(note),
        reviewerName: _cleanName(reviewerName),
      ),
    );
    if (closes) {
      obstacles.put(report.id, _obstacleFor(report, adminUid, now, duration));
    }
  }

  @override
  Future<void> reject(
    ObstacleReport report, {
    required String adminUid,
    String? note,
    String? reviewerName,
  }) async {
    reports.put(
      report.id,
      report.reviewed(
        status: ReportStatus.rejected,
        reviewerUid: adminUid,
        at: _now(),
        note: cleanReviewNote(note),
        reviewerName: _cleanName(reviewerName),
      ),
    );
  }

  @override
  Stream<List<ActiveObstacle>> watchActiveObstacles() =>
      obstacles.watch((items) => items.values.where((o) => o.active).toList());

  @override
  Future<void> deactivateObstacle(String obstacleId) async {
    final o = obstacles[obstacleId];
    if (o == null) return;
    obstacles.put(
      obstacleId,
      ActiveObstacle(
        id: o.id,
        edgeId: o.edgeId,
        category: o.category,
        edgeLabel: o.edgeLabel,
        approvedBy: o.approvedBy,
        createdAt: o.createdAt,
        expiresAt: o.expiresAt,
        active: false,
      ),
    );
  }
}
