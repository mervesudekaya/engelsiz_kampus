import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../auth/auth_service.dart';
import '../models/app_user.dart';
import '../models/help_request.dart';
import '../stream_utils.dart';
import 'demo_samples.dart';

/// Yönetici: gönüllü listesi ve pasife alma.
abstract class VolunteerDirectory {
  /// Gönüllü rolündeki hesaplar, ada göre sıralı.
  Stream<List<VolunteerRecord>> watchVolunteers();

  /// Gönüllüyü pasife alır ([suspended] true) ya da yeniden etkinleştirir.
  /// Pasife alınan gönüllünün müsaitliği de kapanır. Kimin yaptığı
  /// ([adminUid]) ve ne zaman kaydedilir.
  Future<void> setSuspended(
    String volunteerUid,
    bool suspended, {
    required String adminUid,
  });
}

List<VolunteerRecord> _byName(Iterable<VolunteerRecord> items) =>
    items.toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

class FirebaseVolunteerDirectory implements VolunteerDirectory {
  final FirebaseFirestore _db;
  final DateTime Function() _now;

  FirebaseVolunteerDirectory(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  @override
  Stream<List<VolunteerRecord>> watchVolunteers() => _db
      .collection('users')
      .where('role', isEqualTo: UserRole.volunteer.name)
      .snapshots()
      .map(
        (s) => _byName(
          s.docs.map((d) => VolunteerRecord.fromFirestore(d.id, d.data())),
        ),
      );

  @override
  Future<void> setSuspended(
    String volunteerUid,
    bool suspended, {
    required String adminUid,
  }) async {
    final now = _now();
    final batch = _db.batch()
      ..update(_db.collection('users').doc(volunteerUid), {
        'suspended': suspended,
        'suspendedBy': adminUid,
        'suspendedAt': now,
        if (suspended) 'isAvailable': false,
      });
    if (suspended) {
      // Müsait gönüllü sayacından ve kademeli destekten hemen düşsün.
      batch.set(_db.collection('volunteer_presence').doc(volunteerUid), {
        'available': false,
        'updatedAt': now,
      });
    }
    await batch.commit();
  }
}

/// Demo: demo gönüllü hesabı ve simüle gönüllüler, örnek ad ve maillerle.
/// Hiçbiri gerçek kişi değildir.
class DemoVolunteerDirectory implements VolunteerDirectory {
  /// Demo oturumu; testlerde başka bir sahte oturum da olabilir.
  final AuthService auth;
  final List<VolunteerPresence> Function() simulated;
  final DateTime Function() _now;
  final _suspendInfo = <String, (String, DateTime)>{};
  final _ownSuspended = <String>{};
  final _changed = StreamController<void>.broadcast();

  Set<String> get _suspended {
    final demo = auth;
    return demo is DemoAuthService ? demo.suspendedUids : _ownSuspended;
  }

  DemoVolunteerDirectory({
    required this.auth,
    required this.simulated,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const samples = [
    VolunteerRecord(
      uid: 'demo-gonullu',
      displayName: 'Demo gönüllü',
      email: 'demo.gonullu@ogr.kastamonu.edu.tr',
      emailVerified: true,
    ),
    VolunteerRecord(
      uid: 'demo-sim-1',
      displayName: 'Ayşe K. (örnek)',
      email: 'ayse.ornek@ogr.kastamonu.edu.tr',
      emailVerified: true,
      isSample: true,
    ),
    VolunteerRecord(
      uid: 'demo-sim-2',
      displayName: 'Mehmet T. (örnek)',
      email: 'mehmet.ornek@ogr.kastamonu.edu.tr',
      emailVerified: true,
      isSample: true,
    ),
    VolunteerRecord(
      uid: 'demo-sim-3',
      displayName: 'Zeynep A. (örnek)',
      email: 'zeynep.ornek@ogr.kastamonu.edu.tr',
      emailVerified: true,
      isSample: true,
    ),
    VolunteerRecord(
      uid: 'demo-sim-4',
      displayName: 'Can D. (örnek)',
      email: 'can.ornek@ogr.kastamonu.edu.tr',
      emailVerified: true,
      isSample: true,
    ),
    VolunteerRecord(
      uid: '${demoSamplePrefix}gonullu-6',
      displayName: 'Elif S. (örnek)',
      email: 'elif.ornek@ogr.kastamonu.edu.tr',
      isSample: true,
    ),
  ];

  Future<List<VolunteerRecord>> _current() async {
    final available = {for (final v in await auth.availableVolunteers()) v.uid};
    return _byName([
      for (final v in samples)
        VolunteerRecord(
          uid: v.uid,
          displayName: v.displayName,
          email: v.email,
          emailVerified: v.emailVerified,
          isAvailable: available.contains(v.uid),
          suspended: _suspended.contains(v.uid),
          suspendedBy: _suspendInfo[v.uid]?.$1,
          suspendedAt: _suspendInfo[v.uid]?.$2,
          isSample: v.isSample,
        ),
    ]);
  }

  // Müsaitlik ya da pasiflik değişince (sayaç akışı yayın yapar) liste
  // yeniden okunur.
  @override
  Stream<List<VolunteerRecord>> watchVolunteers() => combineLatest2(
    auth.watchAvailableVolunteers(),
    Stream<void>.multi((c) {
      c.add(null);
      final sub = _changed.stream.listen(c.add);
      c.onCancel = sub.cancel;
    }),
    (_, _) => null,
  ).asyncMap((_) => _current());

  @override
  Future<void> setSuspended(
    String volunteerUid,
    bool suspended, {
    required String adminUid,
  }) async {
    _suspendInfo[volunteerUid] = (adminUid, _now());
    final demo = auth;
    if (demo is DemoAuthService) {
      demo.setSuspended(volunteerUid, suspended);
    } else {
      suspended
          ? _ownSuspended.add(volunteerUid)
          : _ownSuspended.remove(volunteerUid);
      _changed.add(null);
    }
  }
}
