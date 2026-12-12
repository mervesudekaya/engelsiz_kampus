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

  const AppUser({
    required this.uid,
    required this.role,
    required this.isAnonymous,
    this.email,
    this.emailVerified = false,
    this.displayName,
    this.isAvailable = false,
  });

  AppUser copyWith({UserRole? role, bool? isAvailable, bool? emailVerified}) =>
      AppUser(
        uid: uid,
        role: role ?? this.role,
        isAnonymous: isAnonymous,
        email: email,
        emailVerified: emailVerified ?? this.emailVerified,
        displayName: displayName,
        isAvailable: isAvailable ?? this.isAvailable,
      );

  /// users/{uid} belgesinin alanları (rol dahil, okuma için).
  static (UserRole, bool, String?) fieldsFrom(Map<String, Object?>? data) => (
    parseEnum(UserRole.values, data?['role'], UserRole.user),
    data?['isAvailable'] == true,
    data?['displayName'] as String?,
  );
}
