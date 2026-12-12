import '../models/app_user.dart';

/// Kastamonu Üniversitesi mail uzantıları ve erişim kuralları.
///
/// Aynı kurallar firestore.rules içinde de vardır: uygulamadaki kontrol
/// kullanıcıya erken ve anlaşılır hata vermek içindir, asıl koruma
/// sunucudaki kurallardır.
abstract final class UniversityDomains {
  /// Öğrenciler ve gönüllüler.
  static const student = 'ogr.kastamonu.edu.tr';

  /// Personel ve yöneticiler.
  static const staff = 'kastamonu.edu.tr';
}

/// Görünmeyen karakterler (sıfır genişlikli boşluk vb.) kopyala-yapıştırla
/// gelebilir; mailde anlamları yoktur.
final _invisible = RegExp('[​-‍⁠﻿]');

/// Mail adresini karşılaştırmaya hazırlar: baştaki/sondaki boşluklar ve
/// görünmeyen karakterler atılır, harfler küçültülür. Türkçe klavyedeki
/// "İ" ve "I" "i" olur ("İ".toLowerCase() noktalı iki karakter verir).
String normalizeEmail(String email) => email
    .replaceAll(_invisible, '')
    .trim()
    .replaceAll('İ', 'i')
    .replaceAll('I', 'i')
    .toLowerCase();

RegExp _domainPattern(String domain) =>
    RegExp('^[^@\\s]+@${RegExp.escape(domain)}\$');

final _studentPattern = _domainPattern(UniversityDomains.student);
final _staffPattern = _domainPattern(UniversityDomains.staff);

/// `...@ogr.kastamonu.edu.tr` mi? (Büyük/küçük harf ve boşluk güvenli.)
bool isStudentEmail(String? email) =>
    email != null && _studentPattern.hasMatch(normalizeEmail(email));

/// `...@kastamonu.edu.tr` mi? Öğrenci maili (`@ogr.`) personel sayılmaz.
bool isStaffEmail(String? email) =>
    email != null && _staffPattern.hasMatch(normalizeEmail(email));

/// Giriş / kayıt ekranının hangi hesap türü için olduğu.
enum AccountKind {
  /// Öğrenci ve gönüllü: @ogr.kastamonu.edu.tr.
  student,

  /// Personel / yönetici: @kastamonu.edu.tr.
  staff,

  /// Uzantısı uygun herhangi biri (Ayarlar'daki genel giriş).
  any,
}

abstract final class AuthMessages {
  static const emptyEmail = 'Mail adresini yaz.';
  static const emptyPassword = 'Şifreni yaz.';
  static const shortPassword = 'Şifren en az 6 karakter olmalı.';
  static const notStudentEmail =
      'Bu mail Kastamonu Üniversitesi öğrenci maili değil. Mailin '
      '@ogr.kastamonu.edu.tr ile bitmeli.';
  static const notStaffEmail =
      'Bu mail Kastamonu Üniversitesi personel maili değil. Mailin '
      '@kastamonu.edu.tr ile bitmeli.';
  static const notUniversityEmail =
      'Bu mail Kastamonu Üniversitesi maili değil. Mailin '
      '@ogr.kastamonu.edu.tr ya da @kastamonu.edu.tr ile bitmeli.';
}

/// Mail uzantısı [kind] için uygun değilse kullanıcıya okunacak hata.
String? emailError(String email, AccountKind kind) {
  if (normalizeEmail(email).isEmpty) return AuthMessages.emptyEmail;
  return switch (kind) {
    AccountKind.student =>
      isStudentEmail(email) ? null : AuthMessages.notStudentEmail,
    AccountKind.staff =>
      isStaffEmail(email) ? null : AuthMessages.notStaffEmail,
    AccountKind.any =>
      isStudentEmail(email) || isStaffEmail(email)
          ? null
          : AuthMessages.notUniversityEmail,
  };
}

/// Bir panele neden girilemediği.
enum AccessDenial {
  /// Giriş yapılmamış (ya da yalnızca görünmez anonim oturum var).
  notSignedIn,

  /// Mail uzantısı bu panel için uygun değil.
  wrongDomain,

  /// Mail doğrulanmamış.
  notVerified,

  /// Firestore'da (users/{uid}.role) gerekli rol tanımlı değil.
  noRole,

  /// Gönüllü, Engelli Öğrenci Birimi tarafından pasife alındı.
  suspended,
}

bool _signedIn(AppUser? user) =>
    user != null && !user.isAnonymous && user.email != null;

/// Yönetici paneli: @kastamonu.edu.tr + doğrulanmış mail + Firestore'da
/// "admin" rolü. Yalnızca uzantı yetmez. null: girebilir.
AccessDenial? adminAccess(AppUser? user) {
  if (!_signedIn(user)) return AccessDenial.notSignedIn;
  if (!isStaffEmail(user!.email)) return AccessDenial.wrongDomain;
  if (!user.emailVerified) return AccessDenial.notVerified;
  if (!user.role.isAdmin) return AccessDenial.noRole;
  return null;
}

/// Gönüllü paneli: @ogr.kastamonu.edu.tr + doğrulanmış mail + Firestore'da
/// "volunteer" rolü. Yönetici de girebilir. null: girebilir.
AccessDenial? volunteerAccess(AppUser? user) {
  if (user != null && user.role.isAdmin) return adminAccess(user);
  if (!_signedIn(user)) return AccessDenial.notSignedIn;
  if (!isStudentEmail(user!.email)) return AccessDenial.wrongDomain;
  if (!user.emailVerified) return AccessDenial.notVerified;
  if (user.role != UserRole.volunteer) return AccessDenial.noRole;
  if (user.suspended) return AccessDenial.suspended;
  return null;
}

bool canUseAdminPanel(AppUser? user) => adminAccess(user) == null;

bool canUseVolunteerPanel(AppUser? user) => volunteerAccess(user) == null;

/// "Yardım İste": öğrenci maili ile giriş yapılmış olmalı (doğrulama
/// gönüllüler için zorunludur, yardım isteyen için değil). Yöneticiler de
/// talep açabilir.
bool canRequestHelp(AppUser? user) =>
    (_signedIn(user) && isStudentEmail(user!.email)) || canUseAdminPanel(user);
