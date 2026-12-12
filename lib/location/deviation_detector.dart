import 'geo_utils.dart';
import 'location_service.dart';

/// Bir konum ölçümü sonrasında sapma algılayıcının kararı.
enum DeviationStatus {
  /// Rotanın üzerinde (eşik içinde).
  onRoute,

  /// Rotadan uzak ölçüm(ler) var ama henüz yeterince art arda değil.
  suspected,

  /// Art arda [DeviationDetector.requiredConsecutive] ölçüm eşiği aştı.
  deviated,

  /// GPS doğruluğu yetersiz; karar verilmedi, sayaç değişmedi.
  unreliable,
}

class DeviationResult {
  final DeviationStatus status;

  /// Rotadaki en yakın kenara mesafe (metre).
  final double distanceMeters;

  /// En yakın kenarın rotadaki sırası (0 = ilk kenar).
  final int nearestSegmentIndex;

  /// O kenar üzerindeki izdüşüm (0 = kenarın başı, 1 = sonu).
  final double fractionAlongSegment;

  /// Eşiği aşan art arda ölçüm sayısı.
  final int consecutiveOffRoute;

  const DeviationResult({
    required this.status,
    required this.distanceMeters,
    required this.nearestSegmentIndex,
    required this.fractionAlongSegment,
    required this.consecutiveOffRoute,
  });
}

/// Kullanıcının rotadan çıkıp çıkmadığına karar verir.
///
/// GPS tek ölçümde kolayca 20-30 metre sıçrayabilir. Yanlış "rotadan
/// çıktınız" uyarısı kullanıcının güvenini sarstığı için:
/// - tek bir uzak ölçümle karar verilmez, art arda [requiredConsecutive]
///   ölçüm eşiği aşmalıdır,
/// - doğruluğu [maxAccuracyMeters]'den kötü (veya bilinmeyen) ölçümlerde
///   hiç karar verilmez; bu ölçümler sayacı ne artırır ne sıfırlar.
class DeviationDetector {
  /// Rotanın düğümleri, sırasıyla. En az iki nokta olmalı.
  final List<GeoPoint> routePoints;

  /// Rotaya bu mesafeden uzak ölçüm "rota dışı" sayılır (metre).
  final double thresholdMeters;

  /// Sapma kabul etmek için gereken art arda rota dışı ölçüm sayısı.
  final int requiredConsecutive;

  /// Bundan kötü doğruluktaki ölçümlerde karar verilmez (metre).
  final double maxAccuracyMeters;

  int _consecutive = 0;

  DeviationDetector({
    required this.routePoints,
    this.thresholdMeters = 15,
    this.requiredConsecutive = 3,
    this.maxAccuracyMeters = 20,
  }) : assert(routePoints.isNotEmpty);

  int get consecutiveOffRoute => _consecutive;

  void reset() => _consecutive = 0;

  /// Rotadaki en yakın kenarı bulur (karar vermeden).
  (double, int, double) nearestSegment(GeoPoint point) {
    if (routePoints.length == 1) {
      return (haversineDistance(point, routePoints.first), 0, 0);
    }
    var best = double.infinity;
    var bestIndex = 0;
    var bestFraction = 0.0;
    for (var i = 0; i < routePoints.length - 1; i++) {
      final p = projectOntoSegment(point, routePoints[i], routePoints[i + 1]);
      if (p.distanceMeters < best) {
        best = p.distanceMeters;
        bestIndex = i;
        bestFraction = p.fraction;
      }
    }
    return (best, bestIndex, bestFraction);
  }

  DeviationResult update(LocationFix fix) {
    final (distance, index, fraction) = nearestSegment(fix.point);
    final DeviationStatus status;
    if (!fix.isAccurate(maxAccuracyMeters)) {
      status = DeviationStatus.unreliable;
    } else if (distance <= thresholdMeters) {
      _consecutive = 0;
      status = DeviationStatus.onRoute;
    } else {
      _consecutive++;
      status = _consecutive >= requiredConsecutive
          ? DeviationStatus.deviated
          : DeviationStatus.suspected;
    }
    return DeviationResult(
      status: status,
      distanceMeters: distance,
      nearestSegmentIndex: index,
      fractionAlongSegment: fraction,
      consecutiveOffRoute: _consecutive,
    );
  }
}
