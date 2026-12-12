/// Uygulamanın adresleri. Seçimler adres parametresiyle taşınır; böylece
/// geri tuşu her ekranı önceki durumuyla geri getirir.
abstract final class AppRoutes {
  /// Ana ekran. Öğrenci için sade ana ekran; gönüllü ve yönetici buraya
  /// gelince sekmeli ana sayfaya ([staffHome]) yönlendirilir.
  static const home = '/';

  /// Gönüllü ve yöneticinin sekmeli ana sayfası.
  static const staffHome = '/ana-sayfa';

  // Öğrencinin sade ekranları.
  static const voiceDestination = '/hedef-sesle';
  static const routeFound = '/rota-bulundu';
  static const quickReport = '/bildir';
  static const studentSettings = '/ayarlar-menu';
  static const welcome = '/hos-geldiniz';
  static const pickTarget = '/hedef';
  static const pickStart = '/baslangic';
  static const compare = '/rota';
  static const steps = '/rota/adimlar';
  static const navigation = '/navigasyon';
  static const whereAmI = '/neredeyim';
  // Alt menünün beş sekmesi.
  static const map = '/harita';
  static const report = '/engel-bildir';
  static const helpTab = '/yardim';
  static const profile = '/profil';

  /// Yardım talebi formu (yardım türü + konum onayı). Gönüllü Desteği
  /// sekmesindeki büyük karttan açılır.
  static const help = '/yardim-talebi';
  static const volunteer = '/gonullu';
  static const admin = '/yonetici';
  static const signIn = '/giris';

  /// Öğrencinin sade, sesli giriş ekranı. "Yardım İste" girişsiz açılınca
  /// buraya yönlendirilir; giriş bitince yardım akışına geçilir.
  static const studentSignIn = '/giris-ogrenci';
  static const settings = '/ayarlar';
  static const analytics = '/analiz';
  static const about = '/hakkinda';

  /// Açılış ekranından rol belirterek giriş: 'gonullu' veya 'yonetici'.
  /// Açılış ekranının üstüne açılır; geri tuşu açılış ekranına döner.
  static String welcomeSignIn(String roleSlug) => Uri(
    path: '$welcome/giris',
    queryParameters: {'rol': roleSlug},
  ).toString();

  /// Profil sekmesinden rol belirterek giriş (başarılı olunca geri döner).
  static String signInAs(String roleSlug) =>
      Uri(path: signIn, queryParameters: {'rol': roleSlug}).toString();

  /// Ayarların tek bir bölümü (Profil sekmesindeki satırlar).
  static String settingsSection(String slug) =>
      Uri(path: settings, queryParameters: {'bolum': slug}).toString();

  /// Hedefe erişilebilir rota özeti; [startId] yoksa başlangıç GPS'ten
  /// bulunur.
  static String routeFoundFor(String targetId, {String? startId}) => Uri(
    path: routeFound,
    queryParameters: {'hedef': targetId, 'baslangic': ?startId},
  ).toString();

  static String pickStartFor(String targetId) =>
      Uri(path: pickStart, queryParameters: {'hedef': targetId}).toString();

  static String compareRoute(String startId, String targetId) => Uri(
    path: compare,
    queryParameters: {'baslangic': startId, 'hedef': targetId},
  ).toString();

  static String routeSteps(String startId, String targetId, String kindSlug) =>
      Uri(
        path: steps,
        queryParameters: {
          'baslangic': startId,
          'hedef': targetId,
          'tur': kindSlug,
        },
      ).toString();

  static String navigate(String startId, String targetId, String kindSlug) =>
      Uri(
        path: navigation,
        queryParameters: {
          'baslangic': startId,
          'hedef': targetId,
          'tur': kindSlug,
        },
      ).toString();
}
