import 'package:engelsiz_kampus/core/data/campus_graph_provider.dart';
import 'package:engelsiz_kampus/routing/cost_profiles.dart';
import 'package:engelsiz_kampus/routing/dijkstra.dart';
import 'package:engelsiz_kampus/routing/route_cost.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart' show demoGraphJson;

void main() {
  final graph = parseCampusGraph(demoGraphJson);
  final edge = {for (final e in graph.edges) e.id: e};

  group('Maliyet dökümü', () {
    test('varsayılan katsayılarla toplam, erişilebilir maliyete eşit', () {
      for (final e in graph.edges) {
        expect(costBreakdown(e).total, accessibleCost(e), reason: e.id);
      }
    });

    test('kalemler: e03 = 40 m + 12 × 50 merdiven', () {
      final b = costBreakdown(edge['e03']!);
      expect(b.length, 40);
      expect(b.stairs, 600);
      expect(b.curbs, 0);
      expect(b.total, 640);
    });

    test('kalemler: e08 bordür ve kesintili yüzey; e09 araç geçişi', () {
      final e08 = costBreakdown(edge['e08']!);
      expect(e08.curbs, 30);
      expect(e08.surface, 20);
      expect(e08.total, 90 + 30 + 20);
      final e09 = costBreakdown(edge['e09']!);
      expect(e09.vehicle, 25);
      expect(e09.curbs, 15);
    });

    test(
      'eğim cezası varsayılanda 0 (navigasyon değişmez), açılınca eklenir',
      () {
        expect(costBreakdown(edge['e12']!).slope, 0);
        const s = RouteCostSettings(
          steepSlopePenalty: 80,
          mildSlopePenalty: 15,
        );
        expect(costBreakdown(edge['e12']!, s).slope, 80); // dik
        expect(costBreakdown(edge['e05']!, s).slope, 15); // hafif
        expect(costBreakdown(edge['e01']!, s).slope, 0); // düz
      },
    );

    test('merdiven yasakken merdivenli kenar aramaya girmez', () {
      const s = RouteCostSettings(avoidStairs: true);
      expect(costBreakdown(edge['e03']!, s).forbidden, isTrue);
      expect(accessibleCost(edge['e03']!, s), isNull);
      expect(accessibleCost(edge['e04']!, s), 50);
    });
  });

  group('Hazır profiller', () {
    test('görme engelli: araç geçişi ve kesintili yüzey cezası varsayılandan '
        'yüksek', () {
      final s = CostProfile.visuallyImpaired.settings;
      const d = RouteCostSettings();
      expect(s.vehicleCrossingPenalty, greaterThan(d.vehicleCrossingPenalty));
      expect(s.brokenTactilePenalty, greaterThan(d.brokenTactilePenalty));
      expect(s.avoidStairs, isFalse);
    });

    test('hareket kısıtlılığı: merdiven yasak, dik eğim cezalı, uyarı var', () {
      final s = CostProfile.mobility.settings;
      expect(s.avoidStairs, isTrue);
      expect(s.steepSlopePenalty, greaterThan(0));
      expect(s.steepSlopePenalty, greaterThan(s.mildSlopePenalty));
      expect(CostProfile.mobility.description, contains('GARANTİ EDİLMEZ'));
      expect(wheelchairWarning, contains('Tekerlekli sandalye'));

      final route = findRoute(graph, 'n03', 'n04', (e) => accessibleCost(e, s));
      expect(route.found, isTrue);
      expect(route.edges.every((e) => e.stairsCount == 0), isTrue);
    });

    test('özel profil uygulamanın varsayılan katsayılarıyla başlar', () {
      expect(CostProfile.custom.settings, const RouteCostSettings());
    });
  });
}
