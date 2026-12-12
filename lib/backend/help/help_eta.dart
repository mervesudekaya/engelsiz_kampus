import '../../core/text/turkish_text.dart';
import '../../location/geo_utils.dart';

/// Talep sahibine söylenecek ad: görünen adın yalnızca ilk sözcüğü
/// ("Ayşe Yılmaz" -> "Ayşe"). Ad yoksa null.
String? volunteerFirstName(String? displayName) {
  final first = displayName?.trim().split(RegExp(r'\s+')).first ?? '';
  return first.isEmpty ? null : first;
}

/// Kuş uçuşu mesafe yürüme yolundan kısadır; yaklaşık %30 eklenir.
const _detourFactor = 1.3;

/// Gönüllünün konumundan talep bölgesine tahmini yürüme süresi (dakika,
/// 1-120 arası). Talepte yalnızca ~200 m'lik yaklaşık bölge olduğundan
/// sonuç kabadır; "yaklaşık" diye söylenir. Konumlardan biri yoksa null.
int? estimateEtaMinutes(GeoPoint? volunteer, double? lat, double? lon) {
  if (volunteer == null || lat == null || lon == null) return null;
  final meters =
      haversineDistance(volunteer, GeoPoint(lat, lon)) * _detourFactor;
  final minutes = (meters / walkingSpeedMetersPerSecond / 60).ceil();
  return minutes.clamp(1, 120);
}
