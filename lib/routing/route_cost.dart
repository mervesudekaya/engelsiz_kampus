import '../models/campus_edge.dart';

/// Rota maliyetinin ayarları. Ceza değerleri "bu engel kaç metre fazladan
/// yürümeye bedel?" sorusunun cevabıdır: 50 ise, bir merdiven basamağından
/// kaçınmak için 50 metreye kadar uzun bir yol tercih edilir.
class RouteCostSettings {
  /// Basamak başına.
  final double stairPenalty;

  /// Bordür başına.
  final double curbPenalty;

  /// Hissedilebilir yüzeyi kesintili (broken) yol parçası başına.
  final double brokenTactilePenalty;

  /// Araç geçişi olan yol parçası başına.
  final double vehicleCrossingPenalty;

  /// Dik eğimli yol parçası başına. Varsayılan 0: uygulamanın rota
  /// hesabı eğime bakmaz; profiller (ör. hareket kısıtlılığı) açar.
  final double steepSlopePenalty;

  /// Hafif eğimli yol parçası başına. Varsayılan 0.
  final double mildSlopePenalty;

  /// "Merdivenden kesinlikle kaçın": true ise merdivenli kenarlar
  /// aramadan tamamen çıkarılır (ceza değil, yasak).
  final bool avoidStairs;

  const RouteCostSettings({
    this.stairPenalty = 50,
    this.curbPenalty = 15,
    this.brokenTactilePenalty = 20,
    this.vehicleCrossingPenalty = 25,
    this.steepSlopePenalty = 0,
    this.mildSlopePenalty = 0,
    this.avoidStairs = false,
  });

  RouteCostSettings copyWith({
    double? stairPenalty,
    double? curbPenalty,
    double? brokenTactilePenalty,
    double? vehicleCrossingPenalty,
    double? steepSlopePenalty,
    double? mildSlopePenalty,
    bool? avoidStairs,
  }) => RouteCostSettings(
    stairPenalty: stairPenalty ?? this.stairPenalty,
    curbPenalty: curbPenalty ?? this.curbPenalty,
    brokenTactilePenalty: brokenTactilePenalty ?? this.brokenTactilePenalty,
    vehicleCrossingPenalty:
        vehicleCrossingPenalty ?? this.vehicleCrossingPenalty,
    steepSlopePenalty: steepSlopePenalty ?? this.steepSlopePenalty,
    mildSlopePenalty: mildSlopePenalty ?? this.mildSlopePenalty,
    avoidStairs: avoidStairs ?? this.avoidStairs,
  );

  Map<String, Object> toJson() => {
    'stairPenalty': stairPenalty,
    'curbPenalty': curbPenalty,
    'brokenTactilePenalty': brokenTactilePenalty,
    'vehicleCrossingPenalty': vehicleCrossingPenalty,
    'steepSlopePenalty': steepSlopePenalty,
    'mildSlopePenalty': mildSlopePenalty,
    'avoidStairs': avoidStairs,
  };

  @override
  bool operator ==(Object other) =>
      other is RouteCostSettings &&
      other.stairPenalty == stairPenalty &&
      other.curbPenalty == curbPenalty &&
      other.brokenTactilePenalty == brokenTactilePenalty &&
      other.vehicleCrossingPenalty == vehicleCrossingPenalty &&
      other.steepSlopePenalty == steepSlopePenalty &&
      other.mildSlopePenalty == mildSlopePenalty &&
      other.avoidStairs == avoidStairs;

  @override
  int get hashCode => Object.hash(
    stairPenalty,
    curbPenalty,
    brokenTactilePenalty,
    vehicleCrossingPenalty,
    steepSlopePenalty,
    mildSlopePenalty,
    avoidStairs,
  );
}

/// Bir kenarın erişilebilir maliyetinin kalemleri (hepsi "metre" cinsinden).
class EdgeCostBreakdown {
  final CampusEdge edge;
  final double length;
  final double stairs;
  final double curbs;

  /// Kesintili hissedilebilir yüzey cezası.
  final double surface;
  final double vehicle;
  final double slope;

  /// [RouteCostSettings.avoidStairs] açıkken merdivenli kenar: aramaya hiç
  /// girmez, [total] anlamsızdır.
  final bool forbidden;

  const EdgeCostBreakdown({
    required this.edge,
    required this.length,
    required this.stairs,
    required this.curbs,
    required this.surface,
    required this.vehicle,
    required this.slope,
    this.forbidden = false,
  });

  double get penalties => stairs + curbs + surface + vehicle + slope;
  double get total => length + penalties;
}

/// Erişilebilir maliyeti kalem kalem hesaplar.
EdgeCostBreakdown costBreakdown(
  CampusEdge edge, [
  RouteCostSettings settings = const RouteCostSettings(),
]) => EdgeCostBreakdown(
  edge: edge,
  length: edge.lengthMeters,
  stairs: settings.stairPenalty * edge.stairsCount,
  curbs: settings.curbPenalty * edge.curbCount,
  surface: edge.tactileSurface == TactileSurface.broken
      ? settings.brokenTactilePenalty
      : 0,
  vehicle: edge.hasVehicleCrossing ? settings.vehicleCrossingPenalty : 0,
  slope: switch (edge.slope) {
    Slope.steep => settings.steepSlopePenalty,
    Slope.mild => settings.mildSlopePenalty,
    Slope.flat || Slope.unknown => 0,
  },
  forbidden: settings.avoidStairs && edge.stairsCount > 0,
);

/// En kısa rota: yalnızca uzunluk.
/// null dönerse kenar aramaya hiç girmez.
double? shortestCost(
  CampusEdge edge, [
  RouteCostSettings settings = const RouteCostSettings(),
]) {
  if (settings.avoidStairs && edge.stairsCount > 0) return null;
  return edge.lengthMeters;
}

/// Erişilebilir rota:
/// uzunluk + 50*basamak + 15*bordür + 20*(kesintili yüzey)
///   + 25*(araç geçişi) + 0*(dik eğim) + 0*(hafif eğim)
/// (katsayılar [settings]'ten gelir). null dönerse kenar aramaya hiç girmez.
double? accessibleCost(
  CampusEdge edge, [
  RouteCostSettings settings = const RouteCostSettings(),
]) {
  final breakdown = costBreakdown(edge, settings);
  return breakdown.forbidden ? null : breakdown.total;
}
