import '../models/campus_edge.dart';

/// Rota maliyetinin ayarları. Ceza değerleri "bu engel kaç metre fazladan
/// yürümeye bedel?" sorusunun cevabıdır: 50 ise, bir merdiven basamağından
/// kaçınmak için 50 metreye kadar uzun bir yol tercih edilir.
class RouteCostSettings {
  final double stairPenalty;
  final double curbPenalty;
  final double brokenTactilePenalty;
  final double vehicleCrossingPenalty;

  /// "Merdivenden kesinlikle kaçın": true ise merdivenli kenarlar
  /// aramadan tamamen çıkarılır (ceza değil, yasak).
  final bool avoidStairs;

  const RouteCostSettings({
    this.stairPenalty = 50,
    this.curbPenalty = 15,
    this.brokenTactilePenalty = 20,
    this.vehicleCrossingPenalty = 25,
    this.avoidStairs = false,
  });
}

/// En kısa rota: yalnızca uzunluk.
/// null dönerse kenar aramaya hiç girmez.
double? shortestCost(CampusEdge edge,
    [RouteCostSettings settings = const RouteCostSettings()]) {
  if (settings.avoidStairs && edge.stairsCount > 0) return null;
  return edge.lengthMeters;
}

/// Erişilebilir rota:
/// uzunluk + 50*merdiven + 15*bordür + 20*(kesintili yüzey) + 25*(araç geçişi)
/// (katsayılar [settings]'ten gelir). null dönerse kenar aramaya hiç girmez.
double? accessibleCost(CampusEdge edge,
    [RouteCostSettings settings = const RouteCostSettings()]) {
  if (settings.avoidStairs && edge.stairsCount > 0) return null;
  var cost = edge.lengthMeters;
  cost += settings.stairPenalty * edge.stairsCount;
  cost += settings.curbPenalty * edge.curbCount;
  if (edge.tactileSurface == TactileSurface.broken) {
    cost += settings.brokenTactilePenalty;
  }
  if (edge.hasVehicleCrossing) {
    cost += settings.vehicleCrossingPenalty;
  }
  return cost;
}
