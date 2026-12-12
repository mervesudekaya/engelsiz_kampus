import 'route_cost.dart';

/// Hareket kısıtlılığı profilinin zorunlu uyarısı.
const wheelchairWarning =
    'Tekerlekli sandalye ile kullanılabilirlik GARANTİ EDİLMEZ: veride '
    'eğim yüzdesi, rampa eğimi, kapı genişliği ve zemin kaplaması '
    'ölçülmemiştir.';

/// Rota analizinde seçilebilen hazır maliyet profilleri.
///
/// Profiller yalnızca "erişilebilir" algoritmanın maliyetini değiştirir;
/// "en kısa" algoritma her zaman yalnızca uzunluğa bakar ve karşılaştırma
/// tabanıdır.
enum CostProfile {
  visuallyImpaired(
    'Görme engelli',
    'Araç geçişi ve kesintili kılavuz yüzey cezası yüksek. Merdiven ve '
        'bordür de cezalıdır ama yasak değildir.',
    RouteCostSettings(
      stairPenalty: 50,
      curbPenalty: 15,
      brokenTactilePenalty: 60,
      vehicleCrossingPenalty: 80,
    ),
  ),
  mobility(
    'Hareket kısıtlılığı',
    'Merdivenli yollar hiç kullanılmaz; dik eğim ve bordür yüksek, hafif '
        'eğim düşük cezalıdır. $wheelchairWarning',
    RouteCostSettings(
      stairPenalty: 0,
      curbPenalty: 40,
      brokenTactilePenalty: 0,
      vehicleCrossingPenalty: 25,
      steepSlopePenalty: 80,
      mildSlopePenalty: 15,
      avoidStairs: true,
    ),
  ),
  custom(
    'Özel',
    'Katsayıları kendiniz belirleyin. Başlangıç değerleri uygulamanın '
        'navigasyonda kullandığı varsayılan katsayılardır.',
    RouteCostSettings(),
  );

  final String label;
  final String description;

  /// Profil seçildiğinde yüklenen katsayılar.
  final RouteCostSettings settings;

  const CostProfile(this.label, this.description, this.settings);
}
