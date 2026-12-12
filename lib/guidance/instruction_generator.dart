import '../location/geo_utils.dart';
import '../models/campus_edge.dart';
import '../models/campus_graph.dart';
import '../models/campus_node.dart';
import '../routing/dijkstra.dart';

extension CampusNodePoint on CampusNode {
  GeoPoint get point => GeoPoint(latitude, longitude);
}

/// Bir düğümde yapılacak hareket.
enum Maneuver {
  start,
  straight,
  slightRight,
  right,
  sharpRight,
  slightLeft,
  left,
  sharpLeft,
  uTurn,
  arrive;

  bool get isTurn => switch (this) {
    start || straight || arrive => false,
    _ => true,
  };

  /// Cümlede kullanılan fiil öbeği.
  String get phrase => switch (this) {
    start => 'yola çıkın',
    straight => 'düz ilerleyin',
    slightRight => 'hafif sağa yönelin',
    right => 'sağa dönün',
    sharpRight => 'keskin sağa dönün',
    slightLeft => 'hafif sola yönelin',
    left => 'sola dönün',
    sharpLeft => 'keskin sola dönün',
    uTurn => 'geri dönün',
    arrive => 'hedefe yaklaştınız',
  };
}

/// Dönüş açısını (gelinen yöne göre, -180 sol .. +180 sağ) harekete çevirir.
///
/// 20 dereceden küçük sapmalar "düz" sayılır: kampüs yolları ve GPS ile
/// ölçülmüş düğüm koordinatları tam doğru değildir.
Maneuver maneuverForAngle(double turnAngle) {
  final a = turnAngle.abs();
  final right = turnAngle > 0;
  if (a < 20) return Maneuver.straight;
  if (a < 45) return right ? Maneuver.slightRight : Maneuver.slightLeft;
  if (a < 135) return right ? Maneuver.right : Maneuver.left;
  if (a < 160) return right ? Maneuver.sharpRight : Maneuver.sharpLeft;
  return Maneuver.uTurn;
}

enum WarningKind {
  stairs,
  curb,
  tactileBroken,
  tactileMissing,
  tactileUnknown,
  steepSlope,
  vehicleCrossing,
  ramp,
}

class StepWarning {
  final WarningKind kind;
  final String text;

  const StepWarning(this.kind, this.text);

  @override
  String toString() => text;
}

/// Sıradaki yol parçası için söylenecek uyarılar.
///
/// Güvenlik notu: bu cümleler yalnızca haritada kayıtlı olanı söyler
/// ("araç geçişi var"). "Karşıya geçmek güvenli" gibi anlık durum iddiası
/// asla üretilmez; uygulama trafiği ve engelleri göremez.
List<StepWarning> edgeWarnings(CampusEdge edge) => [
  if (edge.stairsCount > 0)
    StepWarning(
      WarningKind.stairs,
      'Dikkat, ${edge.stairsCount} basamak merdiven var.',
    ),
  if (edge.curbCount == 1)
    const StepWarning(WarningKind.curb, 'Bordüre dikkat edin.'),
  if (edge.curbCount > 1)
    StepWarning(
      WarningKind.curb,
      '${edge.curbCount} bordür var, bordüre dikkat edin.',
    ),
  if (edge.hasVehicleCrossing)
    const StepWarning(
      WarningKind.vehicleCrossing,
      'Bu bölümde araç geçişi var.',
    ),
  if (edge.tactileSurface == TactileSurface.broken)
    const StepWarning(
      WarningKind.tactileBroken,
      'Hissedilebilir yüzey kesiliyor.',
    ),
  if (edge.tactileSurface == TactileSurface.none)
    const StepWarning(
      WarningKind.tactileMissing,
      'Bu bölümde hissedilebilir yüzey yok.',
    ),
  if (edge.tactileSurface == TactileSurface.unknown)
    const StepWarning(
      WarningKind.tactileUnknown,
      'Bu bölümün hissedilebilir yüzey bilgisi yok.',
    ),
  if (edge.slope == Slope.steep)
    const StepWarning(WarningKind.steepSlope, 'Dik eğim var.'),
  if (edge.hasRamp) const StepWarning(WarningKind.ramp, 'Rampa var.'),
];

/// Rotadaki bir düğümde söylenecek talimat.
class GuidanceStep {
  /// Düğümün rotadaki sırası (route.nodeIds içindeki indeks).
  final int nodeIndex;
  final CampusNode node;
  final Maneuver maneuver;

  /// Gelinen yöne göre dönüş açısı (başlangıç ve varışta null).
  final double? turnAngle;

  /// Bu düğümden sonraki yol parçası (varışta null).
  final CampusEdge? nextEdge;
  final CampusNode? nextNode;

  /// Sonraki yol parçasının uyarıları.
  final List<StepWarning> warnings;

  /// Sesli okunacak tam cümle(ler).
  final String instruction;

  /// Ekranda "Sıradaki" satırında gösterilecek kısa biçim.
  final String shortText;

  const GuidanceStep({
    required this.nodeIndex,
    required this.node,
    required this.maneuver,
    required this.turnAngle,
    required this.nextEdge,
    required this.nextNode,
    required this.warnings,
    required this.instruction,
    required this.shortText,
  });

  bool get isArrival => maneuver == Maneuver.arrive;

  @override
  String toString() =>
      'GuidanceStep($nodeIndex, ${maneuver.name}: $instruction)';
}

/// Bulunmuş bir rotayı düğüm düğüm talimatlara çevirir. Dönen listede her
/// düğüm için tam bir adım vardır: steps[i] = route.nodeIds[i] düğümünde
/// söylenecek talimat.
List<GuidanceStep> generateInstructions(CampusGraph graph, RouteResult route) {
  if (!route.found || route.nodeIds.isEmpty) {
    throw ArgumentError('Bulunamamış bir rota için talimat üretilemez.');
  }
  final nodes = route.nodeIds.map((id) => graph.nodes[id]!).toList();
  final steps = <GuidanceStep>[];

  for (var i = 0; i < nodes.length; i++) {
    final node = nodes[i];
    final isFirst = i == 0;
    final isLast = i == nodes.length - 1;
    final nextEdge = isLast ? null : route.edges[i];
    final nextNode = isLast ? null : nodes[i + 1];

    Maneuver maneuver;
    double? angle;
    if (isLast) {
      maneuver = Maneuver.arrive;
    } else if (isFirst) {
      maneuver = Maneuver.start;
    } else {
      final incoming = bearingDegrees(nodes[i - 1].point, node.point);
      final outgoing = bearingDegrees(node.point, nextNode!.point);
      angle = signedAngleDifference(incoming, outgoing);
      maneuver = maneuverForAngle(angle);
    }

    final warnings = nextEdge == null
        ? const <StepWarning>[]
        : edgeWarnings(nextEdge);
    final landmark = node.landmark?.trim();
    final landmarkSentence = landmark == null || landmark.isEmpty
        ? null
        : 'Yer işareti: $landmark.';

    final String instruction;
    final String shortText;
    if (isLast) {
      instruction = [
        'Hedefe yaklaştınız: ${node.name}.',
        ?landmarkSentence,
        'Rota tamamlandı.',
      ].join(' ');
      shortText = 'Varış: ${node.name}';
    } else {
      final distance = '${nextEdge!.lengthMeters.round()} metre';
      final first = isFirst
          ? '${node.name} noktasından yola çıkın. ${nextNode!.name} yönünde '
                '$distance düz ilerleyin.'
          : '${node.name} noktasında ${maneuver.phrase}.';
      instruction = [
        first,
        ?landmarkSentence,
        if (!isFirst) '${nextNode!.name} yönünde $distance ilerleyin.',
        ...warnings.map((w) => w.text),
      ].join(' ');
      shortText = isFirst
          ? '${nextNode!.name} yönünde $distance ilerleyin'
          : '${node.name}: ${maneuver.phrase}';
    }

    steps.add(
      GuidanceStep(
        nodeIndex: i,
        node: node,
        maneuver: maneuver,
        turnAngle: angle,
        nextEdge: nextEdge,
        nextNode: nextNode,
        warnings: warnings,
        instruction: instruction,
        shortText: shortText,
      ),
    );
  }
  return steps;
}
