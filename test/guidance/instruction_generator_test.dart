import 'package:engelsiz_kampus/core/data/campus_graph_provider.dart';
import 'package:engelsiz_kampus/guidance/instruction_generator.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/models/campus_edge.dart';
import 'package:engelsiz_kampus/models/campus_graph.dart';
import 'package:engelsiz_kampus/models/campus_node.dart';
import 'package:engelsiz_kampus/routing/dijkstra.dart';
import 'package:engelsiz_kampus/routing/route_cost.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart' show demoGraphJson;
import '../routing/test_helpers.dart' as h;

const origin = GeoPoint(39.9, 32.86);

/// A noktasından 60 metre kuzeye (B), oradan [turnBearing] yönüne 50 metre
/// (C) giden üç düğümlü rota. B'de [turnBearing] kadar dönülür.
List<GuidanceStep> stepsWithTurn(
  double turnBearing, {
  CampusEdge Function(CampusEdge)? secondEdge,
  String? landmarkB,
  String? landmarkC,
}) {
  final b = offsetPoint(origin, 0, 60);
  final c = offsetPoint(b, turnBearing, 50);
  CampusNode node(String id, String name, GeoPoint p, [String? landmark]) =>
      CampusNode(
        id: id,
        name: name,
        type: NodeType.junction,
        latitude: p.latitude,
        longitude: p.longitude,
        landmark: landmark,
      );
  final e2 = h.edge('e2', 'B', 'C', 50);
  final graph = CampusGraph(
    nodes: [
      node('A', 'Kapı', origin),
      node('B', 'Meydan', b, landmarkB),
      node('C', 'Kütüphane', c, landmarkC),
    ],
    edges: [h.edge('e1', 'A', 'B', 60), secondEdge?.call(e2) ?? e2],
  );
  final route = findRoute(graph, 'A', 'C', shortestCost);
  return generateInstructions(graph, route);
}

CampusEdge withProps(
  CampusEdge e, {
  int curbs = 0,
  int stairs = 0,
  TactileSurface tactile = TactileSurface.full,
  bool vehicleCrossing = false,
}) => h.edge(
  e.id,
  e.fromNodeId,
  e.toNodeId,
  e.lengthMeters,
  curbs: curbs,
  stairs: stairs,
  tactile: tactile,
  vehicleCrossing: vehicleCrossing,
);

void main() {
  group('Dönüş yönü', () {
    test('90 derece sağ: "sağa dönün"', () {
      final steps = stepsWithTurn(90);
      expect(steps[1].maneuver, Maneuver.right);
      expect(steps[1].instruction, startsWith('Meydan noktasında sağa dönün.'));
      expect(steps[1].turnAngle, closeTo(90, 0.5));
    });

    test('90 derece sol: "sola dönün"', () {
      final steps = stepsWithTurn(270);
      expect(steps[1].maneuver, Maneuver.left);
      expect(steps[1].instruction, startsWith('Meydan noktasında sola dönün.'));
    });

    test('aynı yönde devam: "düz ilerleyin"', () {
      final steps = stepsWithTurn(5);
      expect(steps[1].maneuver, Maneuver.straight);
      expect(
        steps[1].instruction,
        startsWith('Meydan noktasında düz ilerleyin.'),
      );
    });

    test('30 derece: "hafif sağa / sola yönelin"', () {
      expect(stepsWithTurn(30)[1].instruction, contains('hafif sağa yönelin'));
      expect(stepsWithTurn(330)[1].instruction, contains('hafif sola yönelin'));
    });

    test('keskin dönüş ve geri dönüş', () {
      expect(stepsWithTurn(150)[1].maneuver, Maneuver.sharpRight);
      expect(stepsWithTurn(210)[1].maneuver, Maneuver.sharpLeft);
      expect(stepsWithTurn(180)[1].maneuver, Maneuver.uTurn);
    });

    test('açı sınırları', () {
      expect(maneuverForAngle(19), Maneuver.straight);
      expect(maneuverForAngle(-19), Maneuver.straight);
      expect(maneuverForAngle(20), Maneuver.slightRight);
      expect(maneuverForAngle(-44), Maneuver.slightLeft);
      expect(maneuverForAngle(45), Maneuver.right);
      expect(maneuverForAngle(-134), Maneuver.left);
      expect(maneuverForAngle(170), Maneuver.uTurn);
    });

    test('dönüş cümlesi sonraki noktayı ve mesafeyi söyler', () {
      expect(
        stepsWithTurn(90)[1].instruction,
        contains('Kütüphane yönünde 50 metre ilerleyin.'),
      );
    });
  });

  group('Uyarılar', () {
    test('bordürlü kenarda "bordüre dikkat edin"', () {
      final steps = stepsWithTurn(
        90,
        secondEdge: (e) => withProps(e, curbs: 1),
      );
      expect(steps[1].instruction, contains('Bordüre dikkat edin.'));
      expect(steps[1].warnings.map((w) => w.kind), contains(WarningKind.curb));
      // Bordürsüz ilk kenarda uyarı yok.
      expect(steps[0].instruction, isNot(contains('ordür')));
    });

    test('birden çok bordür sayısıyla söylenir', () {
      final steps = stepsWithTurn(
        90,
        secondEdge: (e) => withProps(e, curbs: 2),
      );
      expect(
        steps[1].instruction,
        contains('2 bordür var, bordüre dikkat edin.'),
      );
    });

    test('kesintili kılavuz yüzeyde "hissedilebilir yüzey kesiliyor"', () {
      final steps = stepsWithTurn(
        90,
        secondEdge: (e) => withProps(e, tactile: TactileSurface.broken),
      );
      expect(steps[1].instruction, contains('Hissedilebilir yüzey kesiliyor.'));
    });

    test('merdiven basamak sayısıyla söylenir', () {
      final steps = stepsWithTurn(
        90,
        secondEdge: (e) => withProps(e, stairs: 12),
      );
      expect(steps[1].instruction, contains('12 basamak merdiven var'));
    });

    test(
      'araç geçişi yalnızca bilgi olarak söylenir, güvenlik iddiası yok',
      () {
        final steps = stepsWithTurn(
          90,
          secondEdge: (e) => withProps(e, vehicleCrossing: true),
        );
        expect(steps[1].instruction, contains('Bu bölümde araç geçişi var.'));
        expect(steps[1].instruction.toLowerCase(), isNot(contains('güvenli')));
      },
    );
  });

  group('Başlangıç, yer işareti ve varış', () {
    test('ilk adım yola çıkışı ve ilk mesafeyi söyler', () {
      final first = stepsWithTurn(90).first;
      expect(first.maneuver, Maneuver.start);
      expect(
        first.instruction,
        'Kapı noktasından yola çıkın. Meydan yönünde 60 metre düz ilerleyin.',
      );
    });

    test('yer işareti cümleye katılır', () {
      final steps = stepsWithTurn(90, landmarkB: 'Ortada süs havuzu');
      expect(
        steps[1].instruction,
        'Meydan noktasında sağa dönün. Yer işareti: Ortada süs havuzu. '
        'Kütüphane yönünde 50 metre ilerleyin.',
      );
    });

    test('varış adımı hedefi ve yer işaretini söyler', () {
      final last = stepsWithTurn(90, landmarkC: 'Otomatik kayar kapı').last;
      expect(last.maneuver, Maneuver.arrive);
      expect(last.isArrival, isTrue);
      expect(last.nextEdge, isNull);
      expect(
        last.instruction,
        'Hedefe yaklaştınız: Kütüphane. Yer işareti: Otomatik kayar kapı. '
        'Rota tamamlandı.',
      );
    });

    test('her düğüm için bir adım üretilir', () {
      final steps = stepsWithTurn(90);
      expect(steps.map((s) => s.nodeIndex), [0, 1, 2]);
    });

    test('bulunamamış rota için hata verir', () {
      final graph = h.graph(['A', 'B'], []);
      final route = findRoute(graph, 'A', 'B', shortestCost);
      expect(() => generateInstructions(graph, route), throwsArgumentError);
    });
  });

  group('Demo verisi', () {
    final graph = parseCampusGraph(demoGraphJson);

    test(
      'Ana Giriş - Mühendislik erişilebilir rotası: rampa ve yer işaretleri',
      () {
        final route = findRoute(graph, 'n01', 'n04', accessibleCost);
        final steps = generateInstructions(graph, route);
        expect(steps, hasLength(6));
        expect(steps.first.instruction, startsWith('Ana Giriş noktasından'));
        // Güvenlik Kavşağı -> Merkez Meydan kenarında bir bordür var.
        expect(steps[1].instruction, contains('Bordüre dikkat edin.'));
        expect(steps[3].instruction, contains('Rampa var.'));
        expect(
          steps.last.instruction,
          contains('Yer işareti: Otomatik kayar kapı.'),
        );
      },
    );

    test('hiçbir talimat anlık güvenlik iddiası içermez', () {
      final forbidden = RegExp(
        // "güvenli" ama "Güvenlik Kavşağı" gibi yer adları değil.
        r'güvenli(?!k)|guvenli(?!k)|geçebilirsiniz|geçmek için uygun|'
        r'trafik yok|araç yok',
        caseSensitive: false,
      );
      for (final start in graph.nodes.keys) {
        for (final target in graph.nodes.keys) {
          if (start == target) continue;
          for (final cost in [shortestCost, accessibleCost]) {
            final route = findRoute(graph, start, target, cost);
            if (!route.found) continue;
            for (final step in generateInstructions(graph, route)) {
              expect(
                step.instruction,
                isNot(matches(forbidden)),
                reason: '$start -> $target: ${step.instruction}',
              );
            }
          }
        }
      }
    });
  });
}
