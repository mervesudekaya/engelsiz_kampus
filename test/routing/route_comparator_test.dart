import 'package:engelsiz_kampus/models/campus_edge.dart';
import 'package:engelsiz_kampus/routing/dijkstra.dart';
import 'package:engelsiz_kampus/routing/route_comparator.dart';
import 'package:engelsiz_kampus/routing/route_cost.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

void main() {
  final g = graph(
    ['A', 'B', 'C'],
    [
      edge(
        'kisa',
        'A',
        'C',
        40,
        stairs: 4,
        curbs: 1,
        vehicleCrossing: true,
        tactile: TactileSurface.broken,
      ),
      edge('ab', 'A', 'B', 60),
      edge('bc', 'B', 'C', 60),
    ],
  );

  test('iki rota engel sayılarıyla karşılaştırılır', () {
    final shortest = findRoute(g, 'A', 'C', shortestCost);
    final accessible = findRoute(g, 'A', 'C', accessibleCost);

    final comparison = compareRoutes(shortest, accessible);

    expect(comparison.first.distanceMeters, 40);
    expect(comparison.first.stairs, 4);
    expect(comparison.first.curbs, 1);
    expect(comparison.first.brokenTactileSegments, 1);
    expect(comparison.first.vehicleCrossings, 1);

    expect(comparison.second.distanceMeters, 120);
    expect(comparison.second.stairs, 0);

    expect(comparison.extraDistanceMeters, 80);
    expect(comparison.stairsDifference, -4);
    expect(comparison.summaryLines(), hasLength(5));
  });

  test('farklı uçlu veya bulunamamış rotalar karşılaştırılamaz', () {
    final ac = findRoute(g, 'A', 'C', shortestCost);
    final ab = findRoute(g, 'A', 'B', shortestCost);
    final missing = findRoute(g, 'A', 'X', shortestCost);

    expect(() => compareRoutes(ac, ab), throwsArgumentError);
    expect(() => compareRoutes(ac, missing), throwsArgumentError);
  });
}
