import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../help/help_escalation.dart';
import '../models/app_user.dart';
import '../models/help_request.dart';
import '../stream_utils.dart';
import 'access_policy.dart';

/// Kullanıcıya gösterilecek Türkçe hata.
class AuthFailure implements Exception {
  final String message;

  const AuthFailure(this.message);

  @override
  String toString() => message;
}

/// Mail ve şifreyi ağa gitmeden denetler: uzantı [kind]'a uygun mu, şifre
/// boş mu (kayıtta en az 6 karakter mi)?
void checkCredentials(
  String email,
  String password, {
  required AccountKind kind,
  bool registering = false,
}) {
  final error = emailError(email, kind);
  if (error != null) throw AuthFailure(error);
  if (password.isEmpty) throw const AuthFailure(AuthMessages.emptyPassword);
  if (registering && password.length < 6) {
    throw const AuthFailure(AuthMessages.shortPassword);
  }
}

/// Oturum. Navigasyon, Neredeyim ve Engel Bildir için giriş gerekmez:
/// uygulama görünmez bir anonim oturumla çalışır. "Yardım İste" öğrenci
/// maili, gönüllü ve yönetici panelleri ayrıca doğrulanmış mail ve
/// Firestore'daki rol ister (access_policy.dart).
abstract class AuthService {
  Stream<AppUser?> watchUser();
  AppUser? get currentUser;

  /// Oturum yoksa anonim oturum açar ve users/{uid} belgesini (rol: user)
  /// oluşturur.
  Future<AppUser?> ensureSignedIn();

  /// Mail uzantısı [kind]'a uymuyorsa ağa gitmeden [AuthFailure] atar.
  Future<void> signInWithEmail(
    String email,
    String password, {
    AccountKind kind = AccountKind.any,
  });

  /// Öğrenci / gönüllü hesabı açar (yalnızca @ogr.kastamonu.edu.tr) ve
  /// doğrulama maili gönderir. Anonim oturum varsa hesaba bağlanır; daha
  /// önce gönderilen bildirimler aynı hesapta kalır.
  Future<void> registerStudent(String email, String password);

  /// Doğrulama mailini yeniden gönderir.
  Future<void> sendEmailVerification();

  /// Mail doğrulandı mı diye sunucudan yeniden okur.
  Future<AppUser?> reloadUser();

  /// Çıkış yapar ve anonim kullanıcıya döner.
  Future<void> signOut();

  /// Gönüllünün "Müsaitim" anahtarı. Konum verilirse ~50 metreye
  /// yuvarlanarak yazılır (kademeli destekte en yakın gönüllüleri seçmek
  /// için); kesin konum yazılmaz.
  Future<void> setAvailable(bool value, {double? latitude, double? longitude});

  /// Şu an müsait gönüllüler ve yaklaşık konumları.
  Future<List<VolunteerPresence>> availableVolunteers();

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

  AppUser _toAppUser(User user, Map<String, Object?>? data) {
    final (role, available, name) = AppUser.fieldsFrom(data);
    return AppUser(
      uid: user.uid,
      role: role,
      isAnonymous: user.isAnonymous,
      email: user.email,
      emailVerified: user.emailVerified,
      displayName: name ?? user.displayName,
      isAvailable: available,
      suspended: AppUser.suspendedFrom(data),
    );
  }

  /// Yönetici panelindeki gönüllü listesi mail ve doğrulama durumunu
  /// users/{uid}'den okur: değerler kullanıcının kendi oturumundan yazılır
  /// (kurallar token'daki değerle aynı olmasını şart koşar).
  Future<void> _syncProfile(User user, Map<String, Object?>? data) async {
    final email = user.email;
    if (user.isAnonymous || email == null || data == null) return;
    final normalized = normalizeEmail(email);
    if (data['email'] == normalized &&
        data['emailVerified'] == user.emailVerified) {
      return;
    }
    try {
      await _userDoc(user.uid).update({
        'email': normalized,
        'emailVerified': user.emailVerified,
        'updatedAt': DateTime.now(),
      });
    } on FirebaseException {
      // Liste bilgisi; yazılamazsa giriş yine sürer.
    }
  }

  /// Oturumdaki kullanıcıyı belgesiyle birlikte okur ve [_current]'ı
  /// hemen günceller (yönlendirme, akış yayın yapmadan önce de doğru
  /// kullanıcıyı görsün).
  Future<AppUser?> _load(User? user) async {
    if (user == null) return _current = null;
    final snap = await _userDoc(user.uid).get();
    await _syncProfile(user, snap.data());
    return _current = _toAppUser(user, snap.data());
  }

  // userChanges: giriş / çıkışın yanında reload() sonrası doğrulama
  // değişikliğini de yayınlar.
  @override
  Stream<AppUser?> watchUser() =>
      switchMap<User?, AppUser?>(_auth.userChanges(), (user) {
        if (user == null) {
          _current = null;
          return Stream.value(null);
        }
        return _userDoc(user.uid)
            .snapshots()
            .map((snap) => _current = _toAppUser(user, snap.data()));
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
    return _load(user);
  }

  @override
  Future<void> signInWithEmail(
    String email,
    String password, {
    AccountKind kind = AccountKind.any,
  }) async {
    checkCredentials(email, password, kind: kind);
    try {
      final result = await _auth.signInWithEmailAndPassword(
        email: normalizeEmail(email),
        password: password,
      );
      final user = result.user;
      if (user != null) await _ensureUserDoc(user);
      await _load(user);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
  }

  @override
  Future<void> registerStudent(String email, String password) async {
    checkCredentials(
      email,
      password,
      kind: AccountKind.student,
      registering: true,
    );
    final credential = EmailAuthProvider.credential(
      email: normalizeEmail(email),
      password: password,
    );
    try {
      final current = _auth.currentUser;
      final user = current != null && current.isAnonymous
          ? (await current.linkWithCredential(credential)).user
          : (await _auth.createUserWithEmailAndPassword(
              email: normalizeEmail(email),
              password: password,
            )).user;
      if (user == null) throw const AuthFailure('Hesap açılamadı.');
      await _ensureUserDoc(user);
      await user.sendEmailVerification();
      await _load(user);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
  }

  @override
  Future<void> sendEmailVerification() async {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw const AuthFailure('Önce mailinle giriş yap.');
    }
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
  }

  @override
  Future<AppUser?> reloadUser() async {
    final user = _auth.currentUser;
    if (user == null) return _current = null;
    try {
      await user.reload();
      // Kurallar token'daki email_verified'a bakar: token yenilenmeli.
      await user.getIdToken(true);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
    return _load(_auth.currentUser);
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
  Future<void> setAvailable(
    bool value, {
    double? latitude,
    double? longitude,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const AuthFailure('Oturum açık değil.');
    final now = DateTime.now();
    final share = value && latitude != null && longitude != null;
    final batch = _db.batch()
      ..update(_userDoc(uid), {'isAvailable': value, 'updatedAt': now})
      ..set(_presence.doc(uid), {
        'available': value,
        'updatedAt': now,
        if (share) 'approxLatitude': roundForPresence(latitude),
        if (share) 'approxLongitude': roundForPresence(longitude),
      });
    await batch.commit();
  }

  @override
  Future<List<VolunteerPresence>> availableVolunteers() async {
    final snap = await _presence.where('available', isEqualTo: true).get();
    return [
      for (final d in snap.docs)
        VolunteerPresence(
          uid: d.id,
          approxLatitude: (d.data()['approxLatitude'] as num?)?.toDouble(),
          approxLongitude: (d.data()['approxLongitude'] as num?)?.toDouble(),
        ),
    ];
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
      'Çok fazla deneme yapıldı. Bir süre sonra tekrar dene.',
    'network-request-failed' =>
      'İnternet bağlantısı yok. Bağlantını kontrol et.',
    'operation-not-allowed' =>
      'Bu giriş yöntemi Firebase konsolunda açılmamış.',
    'email-already-in-use' || 'credential-already-in-use' =>
      'Bu mail ile zaten bir hesap var. Giriş yapmayı dene.',
    'weak-password' => AuthMessages.shortPassword,
    _ => 'Giriş yapılamadı (${e.code}).',
  };
}

/// Demo modu: gerçek hesap yok. Rol seçimi üç sabit demo kullanıcısı
/// arasında geçiştir; böylece aynı telefonda talep sahibi ve gönüllü ayrı
/// kişiler gibi denenebilir. Öğrenci girişi simüle edilir: uzantı yine
/// denetlenir ama şifre hiçbir yere gönderilmez ve saklanmaz.
class DemoAuthService implements AuthService {
  static const demoUids = {
    UserRole.user: 'demo-kullanici',
    UserRole.volunteer: 'demo-gonullu',
    UserRole.admin: 'demo-yonetici',
  };

  /// Demo gönüllü ve yöneticinin (doğrulanmış sayılan) mailleri.
  static const demoEmails = {
    UserRole.volunteer: 'demo.gonullu@ogr.kastamonu.edu.tr',
    UserRole.admin: 'demo.yonetici@kastamonu.edu.tr',
  };

  final _controller = StreamController<AppUser?>.broadcast();
  final _availability = <String, bool>{};
  final _positions = <String, (double, double)>{};

  /// Demo: yöneticinin pasife aldığı gönüllüler.
  final suspendedUids = <String>{};

  /// Demo: bu telefondaki demo kişilerine ek olarak "müsait" sayılan
  /// simüle gönüllüler (kademeli destek aşamaları denensin diye).
  List<VolunteerPresence> Function() simulatedVolunteers = () => const [];
  late AppUser _current = _userFor(UserRole.user);

  AppUser _userFor(UserRole role) => AppUser(
    uid: demoUids[role]!,
    role: role,
    isAnonymous: role == UserRole.user,
    email: demoEmails[role],
    emailVerified: role != UserRole.user,
    displayName: 'Demo ${role.label.toLowerCase()}',
    isAvailable: _availability[demoUids[role]] ?? false,
    suspended: suspendedUids.contains(demoUids[role]),
  );

  /// Demo: yönetici bir gönüllüyü pasife alır / yeniden etkinleştirir.
  /// Pasif gönüllü müsait sayılmaz.
  void setSuspended(String uid, bool value) {
    if (value) {
      suspendedUids.add(uid);
      _availability[uid] = false;
    } else {
      suspendedUids.remove(uid);
    }
    if (_current.uid == uid) {
      _emit(
        _current.copyWith(suspended: value, isAvailable: value ? false : null),
      );
    }
    _presenceController.add(null);
  }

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

  /// Demo öğrenci girişi: anonim demo kullanıcısı mailiyle "giriş yapmış"
  /// olur. Uid aynı kalır (gerçekteki hesap bağlama gibi).
  void _signInDemoStudent(String email) => _emit(
    AppUser(
      uid: demoUids[UserRole.user]!,
      role: UserRole.user,
      isAnonymous: false,
      email: normalizeEmail(email),
      displayName: 'Demo öğrenci',
    ),
  );

  @override
  Future<void> signInWithEmail(
    String email,
    String password, {
    AccountKind kind = AccountKind.any,
  }) async {
    checkCredentials(email, password, kind: kind);
    if (!isStudentEmail(email)) {
      throw const AuthFailure(
        'Demo modunda personel hesabı yok. Aşağıdan bir demo rolü seç.',
      );
    }
    _signInDemoStudent(email);
  }

  @override
  Future<void> registerStudent(String email, String password) async {
    checkCredentials(
      email,
      password,
      kind: AccountKind.student,
      registering: true,
    );
    _signInDemoStudent(email);
  }

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<AppUser?> reloadUser() async => _current;

  @override
  Future<void> signOut() async => switchRole(UserRole.user);

  @override
  Future<void> setAvailable(
    bool value, {
    double? latitude,
    double? longitude,
  }) async {
    _availability[_current.uid] = value;
    if (latitude != null && longitude != null) {
      _positions[_current.uid] = (
        roundForPresence(latitude),
        roundForPresence(longitude),
      );
    }
    _emit(_current.copyWith(isAvailable: value));
    _presenceController.add(null);
  }

  final _presenceController = StreamController<void>.broadcast();

  /// Demo: bu telefondaki demo gönüllü / yöneticinin "Müsaitim" anahtarı
  /// sayılır. [isOffline] demo "internet yok" anahtarıdır.
  bool Function() isOffline = () => false;

  @override
  Future<List<VolunteerPresence>> availableVolunteers() async => [
    for (final role in [UserRole.volunteer, UserRole.admin])
      if ((_availability[demoUids[role]] ?? false) &&
          !suspendedUids.contains(demoUids[role]))
        VolunteerPresence(
          uid: demoUids[role]!,
          approxLatitude: _positions[demoUids[role]]?.$1,
          approxLongitude: _positions[demoUids[role]]?.$2,
        ),
    for (final v in simulatedVolunteers())
      if (!suspendedUids.contains(v.uid)) v,
  ];

  VolunteerAvailability get _availabilityNow => VolunteerAvailability(
    count: [
      for (final role in [UserRole.volunteer, UserRole.admin])
        if ((_availability[demoUids[role]] ?? false) &&
            !suspendedUids.contains(demoUids[role]))
          role,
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
