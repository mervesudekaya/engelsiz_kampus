/// Destek ayarları: telefon numaraları, sorumlu birim ve kademeli destek
/// süreleri. Gerçek bilgiler geldiğinde YALNIZCA bu dosya değiştirilir.
///
/// Numara veya birim bilgisi null iken ilgili özellik simülasyonda çalışır
/// ve ekranda "Demo" diye belirtilir.
abstract final class SupportConfig {
  /// Kampüs güvenliğinin telefon numarası, ör. '+903662801234'.
  /// null: henüz yok; "Güvenliği Ara" araması simüle edilir (Demo).
  static const String? securityPhone = null;

  /// Kademeli desteğin son aşamasında haber verilen sorumlu birim.
  static const disabilityUnitName = 'Engelli Öğrenci Birimi';

  /// Birimin bildirim alacağı gerçek kanal (telefon / e-posta / sunucu)
  /// henüz yok: bildirim simüle edilir (Demo). Kanal bağlanınca false.
  static const disabilityUnitIsDemo = true;

  /// Kademeli destek: talep önce bu kadar yakın gönüllüye gider (2-3).
  static const nearbyVolunteerCount = 3;

  /// Yakındaki gönüllülerden bu sürede kabul gelmezse tüm müsait
  /// gönüllülere sorulur.
  static const nearbyStageDuration = Duration(seconds: 60);

  /// Tüm gönüllülerden bu sürede kabul gelmezse sorumlu birime haber
  /// verilir.
  static const allStageDuration = Duration(seconds: 60);

  /// Talep açıldıktan bu kadar sonra hâlâ kabul eden yoksa talep "süresi
  /// doldu" olur.
  static const requestTimeout = Duration(minutes: 10);

  static bool get securityPhoneIsDemo => securityPhone == null;
}
