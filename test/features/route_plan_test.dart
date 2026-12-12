import 'package:engelsiz_kampus/features/route_comparison/route_plan.dart';
import 'package:engelsiz_kampus/models/campus_graph.dart';
import 'package:flutter_test/flutter_test.dart';

import '../routing/test_helpers.dart';

void main() {
  final demo = CampusGraph.fromJson(loadDemoJson());

  test('demo: erişilebilir rota daha uzun ama merdivensiz', () {
    final plan = RoutePlan.compute(demo, 'n01', 'n04', avoidStairs: false);
    expect(plan.found, isTrue);
    expect(plan.stats(RouteKind.shortest).distanceMeters, 180);
    expect(plan.stats(RouteKind.accessible).distanceMeters, 290);
    expect(
      plan.explanation,
      'Erişilebilir rota 110 metre daha uzun ama merdiven içermiyor.',
    );
  });

  test('iki rota aynıysa bunu söyler ve engelleri listeler', () {
    final plan = RoutePlan.compute(demo, 'n01', 'n04', avoidStairs: true);
    expect(plan.routesAreSame, isTrue);
    expect(
      plan.explanation,
      'En kısa rota aynı zamanda erişilebilir rota. Yolda dikkat '
      'edilecekler: 1 bordür.',
    );
  });

  test('erişilebilir rotanın dezavantajı da söylenir', () {
    final g = graph(
      ['a', 'b', 'c'],
      [
        edge('ab', 'a', 'b', 10, stairs: 1),
        edge('ac', 'a', 'c', 10, vehicleCrossing: true),
        edge('cb', 'c', 'b', 10),
      ],
    );
    final plan = RoutePlan.compute(g, 'a', 'b', avoidStairs: false);
    expect(
      plan.explanation,
      'Erişilebilir rota 10 metre daha uzun ama merdiven içermiyor. '
      'Buna karşılık 1 araç geçişi daha fazla içeriyor.',
    );
  });

  test('ulaşılamayan hedefte neden yazılır', () {
    final plan = RoutePlan.compute(demo, 'n01', 'n13', avoidStairs: false);
    expect(plan.found, isFalse);
    expect(plan.failureMessage, contains('kullanılabilir bir yol yok'));
    expect(plan.failureMessage, contains('kapalı yol'));
  });

  test('merdiven yasağı yüzünden rota yoksa ayar önerilir', () {
    final g = graph(['a', 'b'], [edge('ab', 'a', 'b', 10, stairs: 5)]);
    final plan = RoutePlan.compute(g, 'a', 'b', avoidStairs: true);
    expect(plan.failureMessage, contains('Merdivenden kesinlikle kaçın'));
  });

  test('başlangıç ve hedef aynıysa rota verilmez', () {
    final plan = RoutePlan.compute(demo, 'n01', 'n01', avoidStairs: false);
    expect(plan.failureMessage, contains('aynı nokta'));
  });
}
