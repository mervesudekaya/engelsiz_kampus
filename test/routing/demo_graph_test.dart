import 'package:engelsiz_kampus/models/campus_graph.dart';
import 'package:engelsiz_kampus/routing/dijkstra.dart';
import 'package:engelsiz_kampus/routing/graph_validator.dart';
import 'package:engelsiz_kampus/routing/route_cost.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

/// Demo dosyasındaki senaryoların gerçekten çalıştığını kontrol eder.
void main() {
  final json = loadDemoJson();
  final g = CampusGraph.fromJson(json);

  test('demo graf doğrulayıcıdan temiz geçer', () {
    expect(GraphValidator.validate(json), isEmpty);
    expect(g.nodes.length, inInclusiveRange(10, 15));
  });

  test('merdivenli kısa yol / rampalı uzun alternatif', () {
    final shortest = findRoute(g, 'n01', 'n04', shortestCost);
    final accessible = findRoute(g, 'n01', 'n04', accessibleCost);

    expect(shortest.nodeIds, ['n01', 'n02', 'n03', 'n04']);
    expect(accessible.nodeIds, ['n01', 'n02', 'n03', 'n08', 'n09', 'n04']);
    expect(accessible.edges.every((e) => e.stairsCount == 0), isTrue);
  });

  test('kapalı kestirme kullanılmaz', () {
    final route = findRoute(g, 'n05', 'n06', shortestCost);
    expect(route.nodeIds, ['n05', 'n03', 'n06']);
  });

  test('yeni laboratuvar binasına ulaşılamaz', () {
    final route = findRoute(g, 'n01', 'n13', accessibleCost);
    expect(route.failureReason, RouteFailureReason.noPath);
  });

  test('tek yönlü turnike: yemekhaneden otoparka var, tersi dolaşır', () {
    expect(findRoute(g, 'n06', 'n12', shortestCost).nodeIds, ['n06', 'n12']);
    expect(
      findRoute(g, 'n12', 'n06', shortestCost).nodeIds.length,
      greaterThan(2),
    );
  });
}
