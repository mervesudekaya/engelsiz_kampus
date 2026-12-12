import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/app_user.dart';
import '../stream_utils.dart';

/// Kullanıcıya gösterilecek Türkçe hata.
class AuthFailure implements Exception {
  final String message;

  const AuthFailure(this.message);

  @override
  String toString() => message;
}

/// Oturum. Standart kullanıcı anonim girer (üyelik yok); gönüllü ve
/// yönetici e-posta ile girer. Rol users/{uid}.role alanından okunur.
abstract class AuthService {
  Stream<AppUser?> watchUser();
  AppUser? get currentUser;

  /// Oturum yoksa anonim oturum açar ve users/{uid} belgesini (rol: user)
  /// oluşturur.
  Future<AppUser?> ensureSignedIn();

  Future<void> signInWithEmail(String email, String password);

  /// Çıkış yapar ve anonim kullanıcıya döner.
  Future<void> signOut();

  /// Gönüllünün "Müsaitim" anahtarı.
  Future<void> setAvailable(bool value);

  /// Şu an "Müsaitim" diyen gönüllü sayısı (gerçek veri). Kişisel bilgi
  /// içermez; yalnızca sayı.
  Stream<VolunteerAvailability> watchAvailableVolunteers();
}

/// "Gönüllü Desteği" ekranındaki rozetin verisi.
class VolunteerAvailability {
  final int count;

  /// Sunucuya ulaşılamıyor; [count] son bilinen (önbellekteki) değerdir ve
  /// gösterilmez.
  final bool offline;

  const VolunteerAvailability({required this.count, this.offline = false});

  @override
  bool operator ==(Object other) =>
      other is VolunteerAvailability &&
      other.count == count &&
      other.offline == offline;

  @override
  int get hashCode => Object.hash(count, offline);
}

class FirebaseAuthService implements AuthService {
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  AppUser? _current;

  FirebaseAuthService(this._auth, this._db);

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  @override
  AppUser? get currentUser => _current;

  @override
  Stream<AppUser?> watchUser() =>
      switchMap<User?, AppUser?>(_auth.authStateChanges(), (user) {
        if (user == null) {
          _current = null;
          return Stream.value(null);
        }
        return _userDoc(user.uid).snapshots().map((snap) {
          final (role, available, name) = AppUser.fieldsFrom(snap.data());
          return _current = AppUser(
            uid: user.uid,
            role: role,
            isAnonymous: user.isAnonymous,
            email: user.email,
            displayName: name ?? user.displayName,
            isAvailable: available,
          );
        });
      });

  Future<void> _ensureUserDoc(User user) async {
    final doc = _userDoc(user.uid);
    final snap = await doc.get();
    if (snap.exists) return;
    final now = DateTime.now();
    // Kurallar yalnızca role == 'user' ile oluşturmaya izin verir.
    await doc.set({
      'role': UserRole.user.name,
      'isAvailable': false,
      'createdAt': now,
      'updatedAt': now,
    });
  }

  @override
  Future<AppUser?> ensureSignedIn() async {
    var user = _auth.currentUser;
    try {
      user ??= (await _auth.signInAnonymously()).user;
      if (user != null) await _ensureUserDoc(user);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
    if (user == null) return null;
    final snap = await _userDoc(user.uid).get();
    final (role, available, name) = AppUser.fieldsFrom(snap.data());
    return _current = AppUser(
      uid: user.uid,
      role: role,
      isAnonymous: user.isAnonymous,
      email: user.email,
      displayName: name,
      isAvailable: available,
    );
  }

  @override
  Future<void> signInWithEmail(String email, String password) async {
    try {
      final result = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = result.user;
      if (user != null) await _ensureUserDoc(user);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    await ensureSignedIn();
  }

  /// Müsaitlik sayacı: herkesin okuyabildiği, yalnızca "müsait mi"
  /// bilgisini taşıyan belgeler (users/ belgeleri başkalarına kapalı).
  CollectionReference<Map<String, dynamic>> get _presence =>
      _db.collection('volunteer_presence');

  @override
  Future<void> setAvailable(bool value) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const AuthFailure('Oturum açık değil.');
    final now = DateTime.now();
    final batch = _db.batch()
      ..update(_userDoc(uid), {'isAvailable': value, 'updatedAt': now})
      ..set(_presence.doc(uid), {'available': value, 'updatedAt': now});
    await batch.commit();
  }

  @override
  Stream<VolunteerAvailability> watchAvailableVolunteers() => _presence
      .where('available', isEqualTo: true)
      .snapshots(includeMetadataChanges: true)
      .map(
        (s) => VolunteerAvailability(
          count: s.size,
          offline: s.metadata.isFromCache,
        ),
      );

  static String _message(FirebaseAuthException e) => switch (e.code) {
    'invalid-email' => 'E-posta adresi geçersiz.',
    'user-disabled' => 'Bu hesap devre dışı bırakılmış.',
    'user-not-found' ||
    'wrong-password' ||
    'invalid-credential' => 'E-posta veya şifre hatalı.',
    'too-many-requests' =>
      'Çok fazla deneme yapıldı. Bir süre sonra tekrar deneyin.',
    'network-request-failed' =>
      'İnternet bağlantısı yok. Bağlantınızı kontrol edin.',
    'operation-not-allowed' =>
      'Bu giriş yöntemi Firebase konsolunda açılmamış.',
    _ => 'Giriş yapılamadı (${e.code}).',
  };
}

/// Demo modu: hesap yok. Rol seçimi üç sabit demo kullanıcısı arasında
/// geçiştir; böylece aynı telefonda talep sahibi ve gönüllü ayrı kişiler
/// gibi denenebilir.
class DemoAuthService implements AuthService {
  static const demoUids = {
    UserRole.user: 'demo-kullanici',
    UserRole.volunteer: 'demo-gonullu',
    UserRole.admin: 'demo-yonetici',
  };

  final _controller = StreamController<AppUser?>.broadcast();
  final _availability = <String, bool>{};
  late AppUser _current = _userFor(UserRole.user);

  AppUser _userFor(UserRole role) => AppUser(
    uid: demoUids[role]!,
    role: role,
    isAnonymous: role == UserRole.user,
    displayName: 'Demo ${role.label.toLowerCase()}',
    isAvailable: _availability[demoUids[role]] ?? false,
  );

  @override
  AppUser get currentUser => _current;

  @override
  Stream<AppUser?> watchUser() => Stream.multi((controller) {
    controller.add(_current);
    final sub = _controller.stream.listen(controller.add);
    controller.onCancel = sub.cancel;
  });

  void _emit(AppUser user) {
    _current = user;
    _controller.add(user);
  }

  /// Demo modunda e-posta yerine kullanılır.
  void switchRole(UserRole role) => _emit(_userFor(role));

  @override
  Future<AppUser?> ensureSignedIn() async => _current;

  @override
  Future<void> signInWithEmail(String email, String password) async =>
      throw const AuthFailure(
        'Demo modunda e-posta ile giriş yok. Aşağıdan bir demo rolü seçin.',
      );

  @override
  Future<void> signOut() async => switchRole(UserRole.user);

  @override
  Future<void> setAvailable(bool value) async {
    _availability[_current.uid] = value;
    _emit(_current.copyWith(isAvailable: value));
    _presenceController.add(null);
  }

  final _presenceController = StreamController<void>.broadcast();

  /// Demo: bu telefondaki demo gönüllü / yöneticinin "Müsaitim" anahtarı
  /// sayılır. [isOffline] demo "internet yok" anahtarıdır.
  bool Function() isOffline = () => false;

  VolunteerAvailability get _availabilityNow => VolunteerAvailability(
    count: [
      for (final role in [UserRole.volunteer, UserRole.admin])
        if (_availability[demoUids[role]] ?? false) role,
    ].length,
    offline: isOffline(),
  );

  @override
  Stream<VolunteerAvailability> watchAvailableVolunteers() =>
      Stream.multi((controller) {
        controller.add(_availabilityNow);
        final sub = _presenceController.stream.listen(
          (_) => controller.add(_availabilityNow),
        );
        controller.onCancel = sub.cancel;
      });

  /// Demo "internet yok" anahtarı değişince sayacı yeniden yayınlar.
  void notifyPresenceChanged() => _presenceController.add(null);
}
