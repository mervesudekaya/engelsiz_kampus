import 'package:flutter/foundation.dart';

import '../../models/campus_edge.dart';
import '../../models/campus_graph.dart';
import '../../routing/dijkstra.dart';
import '../../routing/route_cost.dart';

/// Rotadaki engel sayısı: merdivenli bölüm + bordür + kesintili kılavuz
/// yüzey bölümü + araç geçişi + dik eğimli bölüm.
///
/// Merdiven, basamak sayısından bağımsız olarak bölüm başına 1 sayılır;
/// 12 basamaklı bir merdiven tek engeldir.
int obstacleCount(Iterable<CampusEdge> edges) {
  var count = 0;
  for (final e in edges) {
    if (e.stairsCount > 0) count++;
    count += e.curbCount;
    if (e.tactileSurface == TactileSurface.broken) count++;
    if (e.hasVehicleCrossing) count++;
    if (e.slope == Slope.steep) count++;
  }
  return count;
}

/// Bir başlangıç-hedef çifti için iki algoritmanın sonucu.
class PairResult {
  final String startId;
  final String targetId;
  final String startName;
  final String targetName;

  /// Yalnızca uzunluk (karşılaştırma tabanı).
  final RouteResult shortest;

  /// Seçilen katsayılarla erişilebilir maliyet.
  final RouteResult accessible;

  const PairResult({
    required this.startId,
    required this.targetId,
    required this.startName,
    required this.targetName,
    required this.shortest,
    required this.accessible,
  });

  /// İki algoritma da rota bulduysa true.
  bool get found => shortest.found && accessible.found;

  /// Bulunamadıysa nedeni.
  String? get failureMessage => found
      ? null
      : (shortest.failureMessage ?? accessible.failureMessage ?? 'Rota yok.');

  double? get shortestDistance => shortest.found ? shortest.lengthMeters : null;
  double? get accessibleDistance =>
      accessible.found ? accessible.lengthMeters : null;
  int? get shortestObstacles =>
      shortest.found ? obstacleCount(shortest.edges) : null;
  int? get accessibleObstacles =>
      accessible.found ? obstacleCount(accessible.edges) : null;

  /// Erişilebilir − en kısa (pozitif: erişilebilir rota daha uzun).
  double? get distanceDifference =>
      found ? accessible.lengthMeters - shortest.lengthMeters : null;

  /// Erişilebilir − en kısa (negatif: erişilebilir rotada daha az engel).
  int? get obstacleDifference =>
      found ? accessibleObstacles! - shortestObstacles! : null;

  /// İki algoritma aynı düğümlerden geçen rotayı mı buldu?
  bool get sameRoute =>
      found && listEquals(shortest.nodeIds, accessible.nodeIds);
}

/// Toplu analizin özeti. Ortalamalar yalnızca rota bulunan çiftler
/// üzerindendir; hiç rota bulunamadıysa null.
class AnalysisSummary {
  final int pairCount;
  final int foundCount;
  final int notFoundCount;
  final int sameRouteCount;
  final double? averageDistanceDifference;
  final double? averageObstacleDifference;

  const AnalysisSummary({
    required this.pairCount,
    required this.foundCount,
    required this.notFoundCount,
    required this.sameRouteCount,
    required this.averageDistanceDifference,
    required this.averageObstacleDifference,
  });

  factory AnalysisSummary.of(List<PairResult> results) {
    final found = results.where((r) => r.found).toList();
    double? average(num Function(PairResult) f) => found.isEmpty
        ? null
        : found.map(f).fold<double>(0, (a, b) => a + b) / found.length;
    return AnalysisSummary(
      pairCount: results.length,
      foundCount: found.length,
      notFoundCount: results.length - found.length,
      sameRouteCount: found.where((r) => r.sameRoute).length,
      averageDistanceDifference: average((r) => r.distanceDifference!),
      averageObstacleDifference: average((r) => r.obstacleDifference!),
    );
  }

  Map<String, Object?> toJson() => {
    'ciftSayisi': pairCount,
    'rotaBulunanCift': foundCount,
    'rotaBulunamayanCift': notFoundCount,
    'ayniRotaCikanCift': sameRouteCount,
    'ortalamaMesafeFarkiMetre': averageDistanceDifference,
    'ortalamaEngelFarki': averageObstacleDifference,
  };
}

/// Birden fazla çift için iki algoritmanın toplu çalıştırılması.
class RouteAnalysis {
  final List<PairResult> results;
  final RouteCostSettings settings;
  final AnalysisSummary summary;

  RouteAnalysis._(this.results, this.settings)
    : summary = AnalysisSummary.of(results);

  /// "En kısa" her zaman yalnızca uzunluğa bakar (merdiven yasağı da
  /// uygulanmaz); [settings] yalnızca "erişilebilir" algoritmaya uygulanır.
  factory RouteAnalysis.run(
    CampusGraph graph,
    List<(String, String)> pairs,
    RouteCostSettings settings,
  ) {
    String name(String id) => graph.nodes[id]?.name ?? id;
    final results = [
      for (final (start, target) in pairs)
        PairResult(
          startId: start,
          targetId: target,
          startName: name(start),
          targetName: name(target),
          shortest: findRoute(graph, start, target, (e) => e.lengthMeters),
          accessible: findRoute(
            graph,
            start,
            target,
            (e) => accessibleCost(e, settings),
          ),
        ),
    ];
    return RouteAnalysis._(results, settings);
  }
}

/// Bir rotanın kenar kenar erişilebilir maliyet dökümü.
List<EdgeCostBreakdown> routeBreakdown(
  RouteResult route,
  RouteCostSettings settings,
) => [for (final e in route.edges) costBreakdown(e, settings)];
