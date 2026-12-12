import 'dart:math' as math;

import '../../guidance/instruction_generator.dart';
import '../../location/geo_utils.dart';
import '../../models/campus_graph.dart';

/// Gönüllülere gösterilecek yaklaşık bölge. Kesin konum DEĞİLDİR.
class ApproximateArea {
  final double? latitude;
  final double? longitude;

  /// Ör. "Merkez Meydan civarı".
  final String label;

  const ApproximateArea(this.latitude, this.longitude, this.label);

  static const unknown = ApproximateArea(null, null, 'Konum bilinmiyor');
}

/// Izgara boyutu (derece). 0,002 derece enlemde ~220 metre.
const approximateGridDegrees = 0.002;

double _snap(double value) =>
    (value / approximateGridDegrees).floorToDouble() * approximateGridDegrees +
    approximateGridDegrees / 2;

/// Kesin konumu ~200 metrelik ızgara hücresinin merkezine yuvarlar ve
/// hücre merkezine en yakın kayıtlı düğümün adıyla etiketler. Böylece
/// gönüllüler kişinin tam yerini değil, yalnızca bölgesini görür.
ApproximateArea approximateArea(CampusGraph graph, GeoPoint? point) {
  if (point == null) return ApproximateArea.unknown;
  final center = GeoPoint(_snap(point.latitude), _snap(point.longitude));
  final lat = double.parse(center.latitude.toStringAsFixed(4));
  final lon = double.parse(center.longitude.toStringAsFixed(4));

  String? nearestName;
  var nearest = double.infinity;
  for (final node in graph.nodes.values) {
    final d = haversineDistance(center, node.point);
    if (d < nearest) {
      nearest = d;
      nearestName = node.name;
    }
  }
  final label = nearestName == null || nearest > 400
      ? 'Kampüs dışında veya kayıtlı olmayan bir bölgede'
      : '$nearestName civarı';
  return ApproximateArea(lat, lon, label);
}

/// İki yaklaşık nokta arasındaki en büyük olası hata (köşegen yarısı).
double approximateAreaRadiusMeters(double latitude) {
  final dLat = approximateGridDegrees * 111195;
  final dLon = dLat * math.cos(latitude * math.pi / 180);
  return math.sqrt(dLat * dLat + dLon * dLon) / 2;
}
