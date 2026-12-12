/// Hissedilebilir (kılavuz) yüzeyin durumu.
enum TactileSurface { full, broken, none, unknown }

/// Yolun eğimi.
enum Slope { flat, mild, steep, unknown }

/// İki düğüm arasındaki yürünebilir yol parçası.
///
/// Erişilebilirlik alanları (merdiven, bordür, yüzey...) bilinçli olarak
/// JSON'da zorunludur: eksik bir "merdiven sayısı"nı sessizce 0 kabul etmek
/// görme engelli bir kullanıcı için tehlikeli olabilir.
class CampusEdge {
  final String id;
  final String fromNodeId;
  final String toNodeId;
  final double lengthMeters;
  final int stairsCount;
  final int curbCount;
  final bool hasRamp;
  final TactileSurface tactileSurface;
  final Slope slope;
  final bool hasVehicleCrossing;

  /// Kapalı yollar (inşaat, bakım) rota aramasında hiç kullanılmaz.
  final bool isClosed;

  /// false ise yol yalnızca fromNodeId -> toNodeId yönünde kullanılabilir.
  final bool isBidirectional;

  const CampusEdge({
    required this.id,
    required this.fromNodeId,
    required this.toNodeId,
    required this.lengthMeters,
    required this.stairsCount,
    required this.curbCount,
    required this.hasRamp,
    required this.tactileSurface,
    required this.slope,
    required this.hasVehicleCrossing,
    required this.isClosed,
    required this.isBidirectional,
  });

  /// JSON'dan okur. Eksik alan veya geçersiz enum değerinde hata fırlatır.
  factory CampusEdge.fromJson(Map<String, dynamic> json) {
    return CampusEdge(
      id: json['id'] as String,
      fromNodeId: json['fromNodeId'] as String,
      toNodeId: json['toNodeId'] as String,
      lengthMeters: (json['lengthMeters'] as num).toDouble(),
      stairsCount: json['stairsCount'] as int,
      curbCount: json['curbCount'] as int,
      hasRamp: json['hasRamp'] as bool,
      tactileSurface: TactileSurface.values.byName(
        json['tactileSurface'] as String,
      ),
      slope: Slope.values.byName(json['slope'] as String),
      hasVehicleCrossing: json['hasVehicleCrossing'] as bool,
      isClosed: json['isClosed'] as bool,
      isBidirectional: json['isBidirectional'] as bool,
    );
  }

  /// Aynı kenarın kapalı/açık hali (ör. simülasyonda "yol kapat").
  CampusEdge copyWith({bool? isClosed}) => CampusEdge(
    id: id,
    fromNodeId: fromNodeId,
    toNodeId: toNodeId,
    lengthMeters: lengthMeters,
    stairsCount: stairsCount,
    curbCount: curbCount,
    hasRamp: hasRamp,
    tactileSurface: tactileSurface,
    slope: slope,
    hasVehicleCrossing: hasVehicleCrossing,
    isClosed: isClosed ?? this.isClosed,
    isBidirectional: isBidirectional,
  );

  @override
  String toString() => 'CampusEdge($id: $fromNodeId -> $toNodeId)';
}
