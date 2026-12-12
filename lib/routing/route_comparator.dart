import '../models/campus_edge.dart';
import 'dijkstra.dart';

/// Bir rotanın kullanıcıya anlatılacak engel sayıları.
class RouteStats {
  final double distanceMeters;
  final int stairs;
  final int curbs;

  /// Hissedilebilir yüzeyi kesintili (broken) olan yol parçası sayısı.
  final int brokenTactileSegments;
  final int vehicleCrossings;

  const RouteStats({
    required this.distanceMeters,
    required this.stairs,
    required this.curbs,
    required this.brokenTactileSegments,
    required this.vehicleCrossings,
  });

  factory RouteStats.fromRoute(RouteResult route) {
    var stairs = 0, curbs = 0, broken = 0, crossings = 0;
    for (final edge in route.edges) {
      stairs += edge.stairsCount;
      curbs += edge.curbCount;
      if (edge.tactileSurface == TactileSurface.broken) broken++;
      if (edge.hasVehicleCrossing) crossings++;
    }
    return RouteStats(
      distanceMeters: route.lengthMeters,
      stairs: stairs,
      curbs: curbs,
      brokenTactileSegments: broken,
      vehicleCrossings: crossings,
    );
  }
}

/// İki rotanın yan yana karşılaştırması. Farklar "ikinci - birinci"
/// olarak hesaplanır (pozitif = ikinci rotada daha fazla).
class RouteComparison {
  final RouteStats first;
  final RouteStats second;

  const RouteComparison(this.first, this.second);

  double get extraDistanceMeters =>
      second.distanceMeters - first.distanceMeters;
  int get stairsDifference => second.stairs - first.stairs;
  int get curbsDifference => second.curbs - first.curbs;
  int get brokenTactileDifference =>
      second.brokenTactileSegments - first.brokenTactileSegments;
  int get vehicleCrossingsDifference =>
      second.vehicleCrossings - first.vehicleCrossings;

  /// Ekran okuyucuya verilebilecek kısa Türkçe satırlar.
  List<String> summaryLines({
    String firstLabel = 'Birinci rota',
    String secondLabel = 'İkinci rota',
  }) {
    String row(String title, num a, num b, String unit) =>
        '$title: $firstLabel $a$unit, $secondLabel $b$unit.';
    return [
      row(
        'Mesafe',
        first.distanceMeters.round(),
        second.distanceMeters.round(),
        ' metre',
      ),
      row('Merdiven basamağı', first.stairs, second.stairs, ''),
      row('Bordür', first.curbs, second.curbs, ''),
      row(
        'Kesintili kılavuz yüzey',
        first.brokenTactileSegments,
        second.brokenTactileSegments,
        ' bölüm',
      ),
      row('Araç geçişi', first.vehicleCrossings, second.vehicleCrossings, ''),
    ];
  }
}

/// Aynı başlangıç ve hedef için bulunmuş iki rotayı karşılaştırır.
/// Rotalardan biri bulunamamışsa veya uçları farklıysa ArgumentError fırlatır;
/// "rota yok" durumunu çağıran taraf karşılaştırmadan önce ele almalı.
RouteComparison compareRoutes(RouteResult first, RouteResult second) {
  if (!first.found || !second.found) {
    throw ArgumentError('Bulunamamış bir rota karşılaştırılamaz.');
  }
  if (first.startId != second.startId || first.targetId != second.targetId) {
    throw ArgumentError(
      'Rotaların başlangıç ve hedefi aynı olmalı: '
      '${first.startId}->${first.targetId} / '
      '${second.startId}->${second.targetId}',
    );
  }
  return RouteComparison(
    RouteStats.fromRoute(first),
    RouteStats.fromRoute(second),
  );
}
