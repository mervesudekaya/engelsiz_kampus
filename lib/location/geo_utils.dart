/// Coğrafi hesaplar: iki nokta arası mesafe, yön açısı, açı farkı ve
/// açı farkını "saat yönü"ne (12 ileri, 3 sağ, 6 geri, 9 sol) çevirme.
library;

import 'dart:math' as math;

/// Dünya'nın ortalama yarıçapı (metre).
const double earthRadiusMeters = 6371000;

/// Enlem / boylam çifti (derece).
class GeoPoint {
  final double latitude;
  final double longitude;

  const GeoPoint(this.latitude, this.longitude);

  @override
  bool operator ==(Object other) =>
      other is GeoPoint &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() =>
      'GeoPoint(${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)})';
}

double _rad(double degrees) => degrees * math.pi / 180;
double _deg(double radians) => radians * 180 / math.pi;

/// İki nokta arasındaki büyük daire mesafesi (Haversine formülü), metre.
double haversineDistance(GeoPoint a, GeoPoint b) {
  final dLat = _rad(b.latitude - a.latitude);
  final dLon = _rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(a.latitude)) *
          math.cos(_rad(b.latitude)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * earthRadiusMeters * math.asin(math.min(1, math.sqrt(h)));
}

/// [from] noktasından [to] noktasına başlangıç yön açısı (kerteriz):
/// 0 = kuzey, 90 = doğu, 180 = güney, 270 = batı. Sonuç 0 ile 360 arasında.
double bearingDegrees(GeoPoint from, GeoPoint to) {
  final lat1 = _rad(from.latitude);
  final lat2 = _rad(to.latitude);
  final dLon = _rad(to.longitude - from.longitude);
  final y = math.sin(dLon) * math.cos(lat2);
  final x =
      math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  return normalizeDegrees(_deg(math.atan2(y, x)));
}

/// Açıyı 0 (dahil) ile 360 (hariç) arasına getirir: -90 -> 270, 370 -> 10.
double normalizeDegrees(double degrees) {
  final result = degrees % 360;
  // Dart'ta % negatif sayı için de pozitif sonuç verir; -0.0'ı da 0 yap.
  return result == 0 ? 0 : result;
}

/// [from] yönünden [to] yönüne dönmek için gereken en kısa açı,
/// -180 (sol) ile +180 (sağ) arasında. Pozitif = saat yönünde (sağa).
double signedAngleDifference(double from, double to) {
  final diff = normalizeDegrees(to - from);
  return diff > 180 ? diff - 360 : diff;
}

/// Göreli açıyı (0 = tam karşı, 90 = sağ) saat yönüne çevirir:
/// 0 -> 12, 90 -> 3, 180 -> 6, 270 (veya -90) -> 9. Sonuç 1..12.
int clockDirection(double relativeDegrees) {
  final hour = (normalizeDegrees(relativeDegrees) / 30).round() % 12;
  return hour == 0 ? 12 : hour;
}

/// "saat 3 yönünde" gibi okunacak ifade.
String clockPhrase(int hour) => 'saat $hour yönünde';

/// [heading] yönüne bakan kullanıcıya göre [from]'dan [to]'ya saat yönü.
int clockDirectionTo(GeoPoint from, GeoPoint to, double heading) =>
    clockDirection(signedAngleDifference(heading, bearingDegrees(from, to)));

/// Bir noktanın [a]-[b] doğru parçasına izdüşümü.
class SegmentProjection {
  /// Noktanın parçaya en kısa mesafesi (metre).
  final double distanceMeters;

  /// İzdüşümün parça üzerindeki yeri: 0 = [a], 1 = [b].
  final double fraction;

  const SegmentProjection(this.distanceMeters, this.fraction);
}

/// [p] noktasının [a]-[b] parçasına en kısa mesafesi. Kampüs ölçeğinde
/// (birkaç yüz metre) yerel düzlem yaklaşımı (eşdikdörtgen izdüşüm)
/// santimetre düzeyinde doğrudur.
SegmentProjection projectOntoSegment(GeoPoint p, GeoPoint a, GeoPoint b) {
  final cosLat = math.cos(_rad((a.latitude + b.latitude) / 2));
  // a'yı orijin kabul eden yerel metre koordinatları.
  (double, double) local(GeoPoint q) => (
    _rad(q.longitude - a.longitude) * cosLat * earthRadiusMeters,
    _rad(q.latitude - a.latitude) * earthRadiusMeters,
  );
  final (bx, by) = local(b);
  final (px, py) = local(p);
  final lengthSquared = bx * bx + by * by;
  final t = lengthSquared == 0
      ? 0.0
      : ((px * bx + py * by) / lengthSquared).clamp(0.0, 1.0);
  final dx = px - t * bx;
  final dy = py - t * by;
  return SegmentProjection(math.sqrt(dx * dx + dy * dy), t);
}

/// [origin]'den [bearing] yönünde [meters] uzaklıktaki nokta.
/// Simülasyonda konumu ilerletmek ve rotadan saptırmak için kullanılır.
GeoPoint offsetPoint(GeoPoint origin, double bearing, double meters) {
  final angular = meters / earthRadiusMeters;
  final lat1 = _rad(origin.latitude);
  final lon1 = _rad(origin.longitude);
  final b = _rad(bearing);
  final lat2 = math.asin(
    math.sin(lat1) * math.cos(angular) +
        math.cos(lat1) * math.sin(angular) * math.cos(b),
  );
  final lon2 =
      lon1 +
      math.atan2(
        math.sin(b) * math.sin(angular) * math.cos(lat1),
        math.cos(angular) - math.sin(lat1) * math.sin(lat2),
      );
  return GeoPoint(_deg(lat2), _deg(lon2));
}
