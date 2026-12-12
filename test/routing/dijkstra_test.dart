import 'package:engelsiz_kampus/models/campus_edge.dart';
import 'package:engelsiz_kampus/routing/dijkstra.dart';
import 'package:engelsiz_kampus/routing/route_cost.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

void main() {
  group('Dijkstra', () {
    test(
      'basit en kısa yol: kısa iki adımlı yol, uzun tek kenara tercih edilir',
      () {
        // A --100-- C  ve  A --30-- B --30-- C
        final g = graph(
          ['A', 'B', 'C'],
          [
            edge('ac', 'A', 'C', 100),
            edge('ab', 'A', 'B', 30),
            edge('bc', 'B', 'C', 30),
          ],
        );

        final route = findRoute(g, 'A', 'C', shortestCost);

        expect(route.found, isTrue);
        expect(route.nodeIds, ['A', 'B', 'C']);
        expect(route.edges.map((e) => e.id), ['ab', 'bc']);
        expect(route.totalCost, 60);
        expect(route.lengthMeters, 60);
      },
    );

    test('kapalı kenar hiç kullanılmaz', () {
      final g = graph(
        ['A', 'B', 'C'],
        [
          edge('ac', 'A', 'C', 10, closed: true),
          edge('ab', 'A', 'B', 50),
          edge('bc', 'B', 'C', 50),
        ],
      );

      final route = findRoute(g, 'A', 'C', shortestCost);

      expect(route.nodeIds, ['A', 'B', 'C']);
      expect(route.edges.any((e) => e.isClosed), isFalse);
    });

    test('merdiven yasağı: merdivenli kenar ceza ne kadar düşük olsa da '
        'kullanılmaz', () {
      final g = graph(
        ['A', 'B', 'C'],
        [
          edge('ac', 'A', 'C', 10, stairs: 1),
          edge('ab', 'A', 'B', 500),
          edge('bc', 'B', 'C', 500),
        ],
      );
      const noPenaltyButBanned = RouteCostSettings(
        stairPenalty: 0,
        avoidStairs: true,
      );

      final route = findRoute(
        g,
        'A',
        'C',
        (e) => accessibleCost(e, noPenaltyButBanned),
      );

      expect(route.nodeIds, ['A', 'B', 'C']);
      expect(route.edges.every((e) => e.stairsCount == 0), isTrue);
    });

    test('merdiven yasağı tek yolu kapatırsa nedeni söylenir', () {
      final g = graph(['A', 'B'], [edge('ab', 'A', 'B', 10, stairs: 5)]);

      final route = findRoute(
        g,
        'A',
        'B',
        (e) => accessibleCost(e, const RouteCostSettings(avoidStairs: true)),
      );

      expect(route.found, isFalse);
      expect(route.failureReason, RouteFailureReason.noPath);
      expect(route.failureMessage, contains('merdiven'));
    });

    test('ulaşılamayan hedef: null değil, nedeni olan sonuç döner', () {
      final g = graph(
        ['A', 'B', 'C'],
        [edge('ab', 'A', 'B', 10), edge('bc', 'B', 'C', 10, closed: true)],
      );

      final route = findRoute(g, 'A', 'C', shortestCost);

      expect(route.found, isFalse);
      expect(route.failureReason, RouteFailureReason.noPath);
      expect(route.failureMessage, contains('kapalı'));
      expect(route.nodeIds, isEmpty);
    });

    test('graf içinde olmayan başlangıç/hedef ayrı nedenle raporlanır', () {
      final g = graph(['A'], []);

      expect(
        findRoute(g, 'X', 'A', shortestCost).failureReason,
        RouteFailureReason.startNotFound,
      );
      expect(
        findRoute(g, 'A', 'X', shortestCost).failureReason,
        RouteFailureReason.targetNotFound,
      );
    });

    test('başlangıç = hedef: tek düğümlü, sıfır maliyetli rota', () {
      final g = graph(['A', 'B'], [edge('ab', 'A', 'B', 10)]);

      final route = findRoute(g, 'A', 'A', shortestCost);

      expect(route.found, isTrue);
      expect(route.nodeIds, ['A']);
      expect(route.edges, isEmpty);
      expect(route.totalCost, 0);
    });

    test('tek yönlü yol yalnızca kendi yönünde kullanılır', () {
      // A -> B tek yönlü ve kısa; B'den A'ya dönüş C üzerinden uzun yoldan.
      final g = graph(
        ['A', 'B', 'C'],
        [
          edge('ab', 'A', 'B', 10, bidirectional: false),
          edge('bc', 'B', 'C', 40),
          edge('ca', 'C', 'A', 40),
        ],
      );

      expect(findRoute(g, 'A', 'B', shortestCost).nodeIds, ['A', 'B']);
      expect(findRoute(g, 'B', 'A', shortestCost).nodeIds, ['B', 'C', 'A']);
    });

    test('tek yönlü yolun tersi tek seçenekse hedefe ulaşılamaz', () {
      final g = graph(
        ['A', 'B'],
        [edge('ab', 'A', 'B', 10, bidirectional: false)],
      );

      expect(findRoute(g, 'B', 'A', shortestCost).found, isFalse);
    });

    test('engel cezası rotayı değiştirir', () {
      // Kısa yol: 40 m ama 2 bordür + araç geçişi + kesintili yüzey.
      // Uzun yol: 100 m, engelsiz.
      final g = graph(
        ['A', 'B', 'C'],
        [
          edge(
            'kisa',
            'A',
            'C',
            40,
            curbs: 2,
            vehicleCrossing: true,
            tactile: TactileSurface.broken,
          ),
          edge('ab', 'A', 'B', 50),
          edge('bc', 'B', 'C', 50),
        ],
      );

      final shortest = findRoute(g, 'A', 'C', shortestCost);
      final accessible = findRoute(g, 'A', 'C', accessibleCost);

      expect(shortest.nodeIds, ['A', 'C']);
      expect(shortest.totalCost, 40);
      // 40 + 2*15 + 20 + 25 = 115 > 100
      expect(accessible.nodeIds, ['A', 'B', 'C']);
      expect(accessible.totalCost, 100);
    });

    test('katsayılar ayardan değiştirilebilir', () {
      final g = graph(
        ['A', 'B', 'C'],
        [
          edge('kisa', 'A', 'C', 40, curbs: 2),
          edge('ab', 'A', 'B', 50),
          edge('bc', 'B', 'C', 50),
        ],
      );

      // Varsayılan: 40 + 30 = 70 < 100, bordürlü kısa yol seçilir.
      expect(findRoute(g, 'A', 'C', accessibleCost).nodeIds, ['A', 'C']);
      // Bordür cezası 40 olunca: 40 + 80 = 120 > 100, uzun yol seçilir.
      const strict = RouteCostSettings(curbPenalty: 40);
      expect(findRoute(g, 'A', 'C', (e) => accessibleCost(e, strict)).nodeIds, [
        'A',
        'B',
        'C',
      ]);
    });
  });
}
