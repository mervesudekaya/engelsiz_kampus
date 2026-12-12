import 'firestore_values.dart';

/// users/{uid}.role. Bu alanı istemci DEĞİŞTİREMEZ (firestore.rules);
/// gönüllü ve yönetici rolleri Firebase konsolundan verilir. Rol tek başına
/// panel açmaz: mail uzantısı ve doğrulama da gerekir (access_policy.dart).
enum UserRole {
  user('Kullanıcı'),
  volunteer('Gönüllü'),
  admin('Yönetici');

  final String label;

  const UserRole(this.label);

  /// Yönetici de gönüllü ekranını kullanabilir.
  bool get canVolunteer => this == volunteer || this == admin;
  bool get isAdmin => this == admin;
}

/// Oturum açmış kullanıcı ve users/{uid} belgesinin özeti.
class AppUser {
  final String uid;
  final UserRole role;

  /// Anonim giriş (standart kullanıcı, üyelik yok).
  final bool isAnonymous;
  final String? email;

  /// Firebase Auth e-posta doğrulaması yapıldı mı?
  final bool emailVerified;
  final String? displayName;

  /// Gönüllünün "Müsaitim" anahtarı.
  final bool isAvailable;

  /// Personel bu gönüllüyü pasife aldı (users/{uid}.suspended). Pasif
  /// gönüllü panele giremez ve müsait sayılmaz.
  final bool suspended;

  const AppUser({
    required this.uid,
    required this.role,
    required this.isAnonymous,
    this.email,
    this.emailVerified = false,
    this.displayName,
    this.isAvailable = false,
    this.suspended = false,
  });

  AppUser copyWith({
    UserRole? role,
    bool? isAvailable,
    bool? emailVerified,
    bool? suspended,
  }) => AppUser(
    uid: uid,
    role: role ?? this.role,
    isAnonymous: isAnonymous,
    email: email,
    emailVerified: emailVerified ?? this.emailVerified,
    displayName: displayName,
    isAvailable: isAvailable ?? this.isAvailable,
    suspended: suspended ?? this.suspended,
  );

  /// users/{uid} belgesinin alanları (rol dahil, okuma için).
  static (UserRole, bool, String?) fieldsFrom(Map<String, Object?>? data) => (
    parseEnum(UserRole.values, data?['role'], UserRole.user),
    data?['isAvailable'] == true,
    data?['displayName'] as String?,
  );

  static bool suspendedFrom(Map<String, Object?>? data) =>
      data?['suspended'] == true;
}

/// Yönetici panelindeki gönüllü satırı (users/{uid}, role: volunteer).
/// Mail ve doğrulama durumu kullanıcının kendi oturumundan yazılır;
/// kurallar token'daki değerle aynı olmasını şart koşar.
class VolunteerRecord {
  final String uid;
  final String? displayName;
  final String? email;
  final bool emailVerified;
  final bool isAvailable;
  final bool suspended;

  /// Pasife alan personelin uid'i.
  final String? suspendedBy;
  final DateTime? suspendedAt;

  /// Demo örnek kaydı.
  final bool isSample;

  const VolunteerRecord({
    required this.uid,
    this.displayName,
    this.email,
    this.emailVerified = false,
    this.isAvailable = false,
    this.suspended = false,
    this.suspendedBy,
    this.suspendedAt,
    this.isSample = false,
  });

  String get label => displayName ?? email ?? uid;

  factory VolunteerRecord.fromFirestore(String uid, Map<String, Object?> d) =>
      VolunteerRecord(
        uid: uid,
        displayName: d['displayName'] as String?,
        email: d['email'] as String?,
        emailVerified: d['emailVerified'] == true,
        isAvailable: d['isAvailable'] == true,
        suspended: d['suspended'] == true,
        suspendedBy: d['suspendedBy'] as String?,
        suspendedAt: parseDate(d['suspendedAt']),
      );

  VolunteerRecord withSuspended(bool value, {String? by, DateTime? at}) =>
      VolunteerRecord(
        uid: uid,
        displayName: displayName,
        email: email,
        emailVerified: emailVerified,
        isAvailable: value ? false : isAvailable,
        suspended: value,
        suspendedBy: by,
        suspendedAt: at,
        isSample: isSample,
      );
}
