import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../local/local_store.dart';
import '../stream_utils.dart';
import '../models/help_request.dart';

enum AcceptOutcome {
  accepted,

  /// Başka bir gönüllü daha önce kabul etti ya da talep kapandı.
  alreadyTaken,

  /// Talep bu gönüllüye sorulmadı (yakın aşamasında başkalarına soruluyor)
  /// ya da gönüllü daha önce "müsait değilim" dedi.
  notOffered,
  notFound,
}

/// Gönüllü yardım talepleri.
abstract class HelpService {
  String newId();

  Future<void> create(HelpRequest request);
  Stream<HelpRequest?> watch(String id);

  /// Gönüllü: bu gönüllüye sorulan açık talepler (yalnızca yaklaşık bölge
  /// içerir). Yakın aşamasında yalnızca sorulan gönüllüler görür;
  /// "müsait değilim" diyene bir daha gösterilmez.
  Stream<List<HelpRequest>> watchOfferedTo(String volunteerUid);

  /// Gönüllü: "Şu an müsait değilim". Talep sahibinin oturumu sıradaki
  /// gönüllüye geçer.
  Future<void> decline(String requestId, String volunteerUid);

  /// Talep sahibi: kademeli destekte aşamayı ilerletir. Talep artık açık
  /// değilse (kabul edildi / kapandı) hiçbir şey yapmaz.
  Future<void> updateStage(
    String requestId, {
    required HelpStage stage,
    List<String>? targetUids,
    DateTime? staffNotifiedAt,
  });

  /// Gönüllü: kendi kabul ettiği, sürmekte olan talepler.
  Stream<List<HelpRequest>> watchAcceptedBy(String volunteerUid);

  /// Talebi kabul eder. İki gönüllü aynı anda basarsa yalnızca biri
  /// kabul eder (Firestore transaction + kural). Talep bu gönüllüye
  /// sorulmadıysa [AcceptOutcome.notOffered].
  ///
  /// [volunteerName] gönüllünün yalnızca adı, [etaMinutes] gönüllünün
  /// konumundan tahmini varış süresi; ikisi de talep sahibine söylenir.
  Future<AcceptOutcome> accept(
    String requestId,
    String volunteerUid, {
    String? volunteerName,
    int? etaMinutes,
  });

  /// Kabul eden gönüllü vazgeçer: talep yeniden açılır (bırakan gönüllüye
  /// bir daha sorulmaz) ve kesin konum belgesi aynı anda silinir.
  /// Talep artık bu gönüllüde değilse hiçbir şey yapmaz.
  Future<void> release(String requestId, String volunteerUid);

  /// Kabul eden gönüllü yola çıktı.
  Future<void> markDeparted(String requestId, String volunteerUid);

  /// Kabul eden gönüllü öğrencinin yanına vardı.
  Future<void> markArrived(String requestId, String volunteerUid);

  /// Talebi bitirir (tamamlandı / iptal / süresi doldu) ve kesin konum
  /// belgesini siler.
  Future<void> finish(String requestId, HelpStatus status);

  /// Talep sahibi: kesin konumunu kabul eden gönüllüyle paylaşır.
  Future<void> shareLocation(HelpLocation location);
  Stream<HelpLocation?> watchLocation(String requestId);

  /// Yönetici: [since]'den beri açılan tüm talepler (her durumda).
  Stream<List<HelpRequest>> watchForStaff({required DateTime since});

  /// Yönetici: birime düşen (aşaması "staff", hâlâ açık) talebi
  /// "İlgileniyorum" diyerek üstlenir. Personel kabul eden olarak
  /// kaydedilir; talep sahibine "Engelli Öğrenci Birimi kabul etti" denir.
  /// Başka aşamadaki talep için [AcceptOutcome.notOffered] döner.
  Future<AcceptOutcome> claimForStaff(String requestId, String staffUid);
}

/// Personel üstlenince talep sahibine okunan ad.
const staffClaimName = 'Engelli Öğrenci Birimi';

List<HelpRequest> _byDate(Iterable<HelpRequest> items) =>
    items.toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));

class FirebaseHelpService implements HelpService {
  final FirebaseFirestore _db;
  final DateTime Function() _now;

  FirebaseHelpService(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection('help_requests');
  CollectionReference<Map<String, dynamic>> get _locations =>
      _db.collection('help_locations');

  @override
  String newId() => _requests.doc().id;

  @override
  Future<void> create(HelpRequest request) =>
      _requests.doc(request.id).set(request.toFirestore());

  @override
  Stream<HelpRequest?> watch(String id) => _requests
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? HelpRequest.fromFirestore(s.id, s.data()!) : null);

  // Kurallar gönüllünün yalnızca kendisine sorulan talepleri okumasına
  // izin verir; sorgu da bunu garanti etmeli: (1) herkese açık aşamadaki
  // talepler, (2) yakın aşamasında bu gönüllüye sorulanlar.
  @override
  Stream<List<HelpRequest>> watchOfferedTo(String volunteerUid) {
    List<HelpRequest> parse(QuerySnapshot<Map<String, dynamic>> s) => [
      for (final d in s.docs) HelpRequest.fromFirestore(d.id, d.data()),
    ];
    final open = _requests.where('status', isEqualTo: HelpStatus.open.name);
    final everyone = open
        .where('stage', whereIn: [HelpStage.all.name, HelpStage.staff.name])
        .snapshots()
        .map(parse);
    final nearby = open
        .where('stage', isEqualTo: HelpStage.nearby.name)
        .where('targetUids', arrayContains: volunteerUid)
        .snapshots()
        .map(parse);
    return combineLatest2(
      everyone,
      nearby,
      (a, b) => _byDate([...a, ...b].where((r) => r.isOfferedTo(volunteerUid))),
    );
  }

  @override
  Future<void> release(String requestId, String volunteerUid) async {
    final ref = _requests.doc(requestId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final request = HelpRequest.fromFirestore(snap.id, snap.data()!);
      if (request.status != HelpStatus.accepted ||
          request.acceptedBy != volunteerUid) {
        return;
      }
      tx
        ..update(ref, {
          'status': HelpStatus.open.name,
          'acceptedBy': null,
          'acceptedAt': FieldValue.delete(),
          'volunteerName': FieldValue.delete(),
          'etaMinutes': FieldValue.delete(),
          'departedAt': FieldValue.delete(),
          'arrivedAt': FieldValue.delete(),
          'claimedByStaff': FieldValue.delete(),
          'declinedBy': [...request.declinedBy, volunteerUid],
        })
        ..delete(_locations.doc(requestId));
    });
  }

  Future<void> _markProgress(
    String requestId,
    String volunteerUid,
    String field,
  ) async {
    final ref = _requests.doc(requestId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final request = HelpRequest.fromFirestore(snap.id, snap.data()!);
      if (request.status != HelpStatus.accepted ||
          request.acceptedBy != volunteerUid ||
          snap.data()![field] != null) {
        return;
      }
      tx.update(ref, {field: _now()});
    });
  }

  @override
  Future<void> markDeparted(String requestId, String volunteerUid) =>
      _markProgress(requestId, volunteerUid, 'departedAt');

  @override
  Future<void> markArrived(String requestId, String volunteerUid) =>
      _markProgress(requestId, volunteerUid, 'arrivedAt');

  @override
  Future<void> decline(String requestId, String volunteerUid) async {
    final ref = _requests.doc(requestId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final request = HelpRequest.fromFirestore(snap.id, snap.data()!);
      if (request.status != HelpStatus.open ||
          request.declinedBy.contains(volunteerUid)) {
        return;
      }
      tx.update(ref, {
        'declinedBy': [...request.declinedBy, volunteerUid],
      });
    });
  }

  @override
  Future<void> updateStage(
    String requestId, {
    required HelpStage stage,
    List<String>? targetUids,
    DateTime? staffNotifiedAt,
  }) async {
    final ref = _requests.doc(requestId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      if (snap.data()!['status'] != HelpStatus.open.name) return;
      tx.update(ref, {
        'stage': stage.name,
        'targetUids': ?targetUids,
        'stageStartedAt': _now(),
        'staffNotifiedAt': ?staffNotifiedAt,
      });
    });
  }

  @override
  Stream<List<HelpRequest>> watchAcceptedBy(String volunteerUid) => _requests
      .where('acceptedBy', isEqualTo: volunteerUid)
      .snapshots()
      .map(
        (s) => _byDate(
          s.docs
              .map((d) => HelpRequest.fromFirestore(d.id, d.data()))
              .where((r) => r.status == HelpStatus.accepted),
        ),
      );

  @override
  Future<AcceptOutcome> accept(
    String requestId,
    String volunteerUid, {
    String? volunteerName,
    int? etaMinutes,
  }) async {
    final ref = _requests.doc(requestId);
    try {
      return await _db.runTransaction((tx) async {
        final snap = await tx.get(ref);
        if (!snap.exists) return AcceptOutcome.notFound;
        final request = HelpRequest.fromFirestore(snap.id, snap.data()!);
        if (request.status != HelpStatus.open) {
          return AcceptOutcome.alreadyTaken;
        }
        if (!request.isOfferedTo(volunteerUid)) return AcceptOutcome.notOffered;
        tx.update(ref, {
          'status': HelpStatus.accepted.name,
          'acceptedBy': volunteerUid,
          'acceptedAt': _now(),
          'volunteerName': ?volunteerName,
          'etaMinutes': ?etaMinutes,
        });
        return AcceptOutcome.accepted;
      });
    } on FirebaseException catch (e) {
      // Kural "status == open" şartını sağlamayan güncellemeyi reddeder.
      if (e.code == 'permission-denied' || e.code == 'aborted') {
        return AcceptOutcome.alreadyTaken;
      }
      rethrow;
    }
  }

  @override
  Future<void> finish(String requestId, HelpStatus status) async {
    assert(status.isFinished);
    final batch = _db.batch()
      ..update(_requests.doc(requestId), {
        'status': status.name,
        'closedAt': _now(),
      })
      ..delete(_locations.doc(requestId));
    await batch.commit();
  }

  @override
  Stream<List<HelpRequest>> watchForStaff({required DateTime since}) =>
      _requests
          .where('createdAt', isGreaterThanOrEqualTo: since)
          .snapshots()
          .map(
            (s) => _byDate(
              s.docs.map((d) => HelpRequest.fromFirestore(d.id, d.data())),
            ),
          );

  @override
  Future<AcceptOutcome> claimForStaff(String requestId, String staffUid) async {
    final ref = _requests.doc(requestId);
    try {
      return await _db.runTransaction((tx) async {
        final snap = await tx.get(ref);
        if (!snap.exists) return AcceptOutcome.notFound;
        final request = HelpRequest.fromFirestore(snap.id, snap.data()!);
        if (request.status != HelpStatus.open) {
          return AcceptOutcome.alreadyTaken;
        }
        if (request.stage != HelpStage.staff ||
            request.requesterUid == staffUid) {
          return AcceptOutcome.notOffered;
        }
        tx.update(ref, {
          'status': HelpStatus.accepted.name,
          'acceptedBy': staffUid,
          'acceptedAt': _now(),
          'volunteerName': staffClaimName,
          'claimedByStaff': true,
        });
        return AcceptOutcome.accepted;
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'aborted') {
        return AcceptOutcome.alreadyTaken;
      }
      rethrow;
    }
  }

  @override
  Future<void> shareLocation(HelpLocation location) =>
      _locations.doc(location.requestId).set(location.toFirestore());

  @override
  Stream<HelpLocation?> watchLocation(String requestId) => _locations
      .doc(requestId)
      .snapshots()
      .map(
        (s) => s.exists ? HelpLocation.fromFirestore(s.id, s.data()!) : null,
      );
}

/// Demo modu: talepler yalnızca bu telefonun belleğindedir; hiçbir
/// gönüllüye bildirim gitmez. firestore.rules'taki temel kuralları taklit
/// eder (kabul yalnızca açık talepte, kendi talebini kabul edemez).
class LocalHelpService implements HelpService {
  final LocalCollection<HelpRequest> requests;
  final LocalCollection<HelpLocation> locations;
  final DateTime Function() _now;

  LocalHelpService({
    required this.requests,
    required this.locations,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  @override
  String newId() => randomId();

  @override
  Future<void> create(HelpRequest request) async =>
      requests.put(request.id, request);

  @override
  Stream<HelpRequest?> watch(String id) => requests.watch((m) => m[id]);

  @override
  Stream<List<HelpRequest>> watchOfferedTo(String volunteerUid) =>
      requests.watch(
        (m) => _byDate(m.values.where((r) => r.isOfferedTo(volunteerUid))),
      );

  @override
  Future<void> decline(String requestId, String volunteerUid) async {
    final request = requests[requestId];
    if (request == null ||
        request.status != HelpStatus.open ||
        request.declinedBy.contains(volunteerUid)) {
      return;
    }
    requests.put(
      requestId,
      request.copyWith(declinedBy: [...request.declinedBy, volunteerUid]),
    );
  }

  @override
  Future<void> updateStage(
    String requestId, {
    required HelpStage stage,
    List<String>? targetUids,
    DateTime? staffNotifiedAt,
  }) async {
    final request = requests[requestId];
    if (request == null || request.status != HelpStatus.open) return;
    requests.put(
      requestId,
      request.copyWith(
        stage: stage,
        targetUids: targetUids,
        stageStartedAt: _now(),
        staffNotifiedAt: staffNotifiedAt,
      ),
    );
  }

  @override
  Stream<List<HelpRequest>> watchAcceptedBy(String volunteerUid) =>
      requests.watch(
        (m) => _byDate(
          m.values.where(
            (r) =>
                r.acceptedBy == volunteerUid && r.status == HelpStatus.accepted,
          ),
        ),
      );

  @override
  Future<AcceptOutcome> accept(
    String requestId,
    String volunteerUid, {
    String? volunteerName,
    int? etaMinutes,
  }) async {
    final request = requests[requestId];
    if (request == null) return AcceptOutcome.notFound;
    if (request.status != HelpStatus.open ||
        request.requesterUid == volunteerUid) {
      return AcceptOutcome.alreadyTaken;
    }
    if (!request.isOfferedTo(volunteerUid)) return AcceptOutcome.notOffered;
    requests.put(
      requestId,
      request.copyWith(
        status: HelpStatus.accepted,
        acceptedBy: volunteerUid,
        acceptedAt: _now(),
        volunteerName: volunteerName,
        etaMinutes: etaMinutes,
      ),
    );
    return AcceptOutcome.accepted;
  }

  @override
  Stream<List<HelpRequest>> watchForStaff({required DateTime since}) =>
      requests.watch(
        (m) => _byDate(m.values.where((r) => !r.createdAt.isBefore(since))),
      );

  @override
  Future<AcceptOutcome> claimForStaff(String requestId, String staffUid) async {
    final request = requests[requestId];
    if (request == null) return AcceptOutcome.notFound;
    if (request.status != HelpStatus.open) return AcceptOutcome.alreadyTaken;
    if (request.stage != HelpStage.staff || request.requesterUid == staffUid) {
      return AcceptOutcome.notOffered;
    }
    requests.put(
      requestId,
      request.copyWith(
        status: HelpStatus.accepted,
        acceptedBy: staffUid,
        acceptedAt: _now(),
        volunteerName: staffClaimName,
        claimedByStaff: true,
      ),
    );
    return AcceptOutcome.accepted;
  }

  @override
  Future<void> release(String requestId, String volunteerUid) async {
    final request = requests[requestId];
    if (request == null ||
        request.status != HelpStatus.accepted ||
        request.acceptedBy != volunteerUid) {
      return;
    }
    requests.put(requestId, request.released(volunteerUid));
    locations.remove(requestId);
  }

  @override
  Future<void> markDeparted(String requestId, String volunteerUid) async {
    final request = requests[requestId];
    if (request == null ||
        request.status != HelpStatus.accepted ||
        request.acceptedBy != volunteerUid ||
        request.departedAt != null) {
      return;
    }
    requests.put(requestId, request.copyWith(departedAt: _now()));
  }

  @override
  Future<void> markArrived(String requestId, String volunteerUid) async {
    final request = requests[requestId];
    if (request == null ||
        request.status != HelpStatus.accepted ||
        request.acceptedBy != volunteerUid ||
        request.arrivedAt != null) {
      return;
    }
    requests.put(requestId, request.copyWith(arrivedAt: _now()));
  }

  @override
  Future<void> finish(String requestId, HelpStatus status) async {
    final request = requests[requestId];
    if (request != null) {
      requests.put(
        requestId,
        request.copyWith(status: status, closedAt: _now()),
      );
    }
    locations.remove(requestId);
  }

  @override
  Future<void> shareLocation(HelpLocation location) async {
    final request = requests[location.requestId];
    if (request == null ||
        request.status != HelpStatus.accepted ||
        request.acceptedBy != location.volunteerUid) {
      throw StateError('Konum yalnızca kabul edilmiş talepte paylaşılır.');
    }
    locations.put(location.requestId, location);
  }

  @override
  Stream<HelpLocation?> watchLocation(String requestId) =>
      locations.watch((m) => m[requestId]);
}
