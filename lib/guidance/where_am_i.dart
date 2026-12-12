import '../location/geo_utils.dart';
import '../location/location_service.dart';
import '../models/campus_edge.dart';
import '../models/campus_graph.dart';
import '../models/campus_node.dart';
import 'instruction_generator.dart';

/// "Neredeyim?" sorusunun cevabı.
class WhereAmIAnswer {
  /// Sesli okunacak ve ekranda gösterilecek cümle.
  final String text;
  final CampusNode? nearestNode;
  final double? distanceMeters;

  /// Konum doğruluğu kesin konuşmaya yetiyor mu?
  final bool reliable;

  const WhereAmIAnswer({
    required this.text,
    this.nearestNode,
    this.distanceMeters,
    this.reliable = false,
  });
}

/// En yakın kayıtlı düğüm ve uzaklığı.
(CampusNode, double)? nearestNode(CampusGraph graph, GeoPoint point) {
  CampusNode? best;
  var bestDistance = double.infinity;
  for (final node in graph.nodes.values) {
    final d = haversineDistance(point, node.point);
    if (d < bestDistance) {
      best = node;
      bestDistance = d;
    }
  }
  return best == null ? null : (best, bestDistance);
}

/// Mesafeyi konuşma diline çevirir: GPS'in hassasiyetinden daha kesin
/// görünmemek için 5 metreye yuvarlanır.
String approximateDistance(double meters) {
  if (meters < 8) return 'birkaç metre';
  return 'yaklaşık ${(meters / 5).round() * 5} metre';
}

/// Kullanıcının konumunu en yakın kayıtlı düğüm üzerinden anlatır.
///
/// Doğruluk [maxAccuracyMeters]'den kötüyse (veya bilinmiyorsa) kesin
/// konuşmaz: "Konumunuz kesin belirlenemiyor, en yakın kayıtlı nokta ...".
/// Yön (saat yönü) yalnızca doğruluk iyiyse ve pusula yönü biliniyorsa
/// söylenir.
WhereAmIAnswer describeWhereAmI(
  CampusGraph graph,
  LocationFix? fix, {
  double maxAccuracyMeters = 20,
  double farAwayMeters = 150,
}) {
  if (fix == null) {
    return const WhereAmIAnswer(
      text:
          'Konumunuz alınamadı. GPS sinyali olmayabilir. Bulunduğunuz '
          'yeri çevrenizdekilere veya kampüs görevlilerine sorabilirsiniz.',
    );
  }
  final nearest = nearestNode(graph, fix.point);
  if (nearest == null) {
    return const WhereAmIAnswer(text: 'Kampüs haritasında kayıtlı nokta yok.');
  }
  final (node, distance) = nearest;
  final reliable = fix.isAccurate(maxAccuracyMeters);
  final landmark = node.landmark?.trim();
  final landmarkSentence = landmark == null || landmark.isEmpty
      ? null
      : 'Yer işareti: $landmark.';
  final distanceText = approximateDistance(distance);

  final String first;
  if (!reliable) {
    first =
        'Konumunuz kesin belirlenemiyor, en yakın kayıtlı nokta '
        '${node.name} olabilir, $distanceText uzaklıkta.';
  } else if (distance > farAwayMeters) {
    first =
        'Kayıtlı kampüs noktalarından uzaktasınız. En yakın kayıtlı '
        'nokta ${node.name}, $distanceText uzaklıkta.';
  } else {
    final heading = fix.heading;
    final direction = heading == null || distance < 8
        ? ''
        : ', ${clockPhrase(clockDirectionTo(fix.point, node.point, heading))}';
    first =
        'En yakın kayıtlı nokta ${node.name}, '
        '$distanceText uzaklıkta$direction.';
  }

  return WhereAmIAnswer(
    text: [first, ?landmarkSentence].join(' '),
    nearestNode: node,
    distanceMeters: distance,
    reliable: reliable,
  );
}

/// Testlerde ve başlangıç seçiminde kullanılan yardımcı: konumdan en yakın
/// düğümü, yeterince yakın ve doğruysa döndürür.
({String? nodeId, String message}) startNodeFromFix(
  LocationFix? fix,
  WhereAmIAnswer answer, {
  double maxDistanceMeters = 30,
}) {
  if (fix == null) {
    return (
      nodeId: null,
      message: 'Konumunuz alınamadı. Başlangıç noktasını listeden seçin.',
    );
  }
  if (!answer.reliable) {
    return (
      nodeId: null,
      message:
          '${answer.text} Konum kesin olmadığı için başlangıç noktasını '
          'listeden seçin.',
    );
  }
  final distance = answer.distanceMeters ?? double.infinity;
  if (distance > maxDistanceMeters) {
    return (
      nodeId: null,
      message:
          '${answer.text} Kayıtlı bir noktaya yeterince yakın değilsiniz; '
          'başlangıç noktasını listeden seçin.',
    );
  }
  return (nodeId: answer.nearestNode!.id, message: answer.text);
}

/// Konuma en yakın yol parçası (engel bildirimi için).
class NearestEdge {
  final CampusEdge edge;
  final double distanceMeters;

  /// "Merkez Meydan – Rampa Başı" biçiminde ad.
  final String label;

  const NearestEdge(this.edge, this.distanceMeters, this.label);
}

/// [point]'e en yakın kenarı bulur (kapalı kenarlar dahil: kapalı bir yol
/// da bildirilebilir).
NearestEdge? nearestEdge(CampusGraph graph, GeoPoint point) {
  NearestEdge? best;
  for (final edge in graph.edges) {
    final from = graph.nodes[edge.fromNodeId];
    final to = graph.nodes[edge.toNodeId];
    if (from == null || to == null) continue;
    final d = projectOntoSegment(point, from.point, to.point).distanceMeters;
    if (best == null || d < best.distanceMeters) {
      best = NearestEdge(edge, d, '${from.name} – ${to.name}');
    }
  }
  return best;
}
