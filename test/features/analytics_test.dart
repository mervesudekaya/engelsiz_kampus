import 'dart:convert';

import 'package:engelsiz_kampus/core/data/campus_graph_provider.dart';
import 'package:engelsiz_kampus/features/analytics/analytics_controller.dart';
import 'package:engelsiz_kampus/features/analytics/analytics_export.dart';
import 'package:engelsiz_kampus/features/analytics/route_analysis.dart';
import 'package:engelsiz_kampus/routing/cost_profiles.dart';
import 'package:engelsiz_kampus/routing/route_cost.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart' show demoGraphJson;

void main() {
  final graph = parseCampusGraph(demoGraphJson);
  final pairs = defaultAnalysisPairs(graph);
  PairResult pair(RouteAnalysis a, String s, String t) =>
      a.results.singleWhere((r) => r.startId == s && r.targetId == t);

  test('varsayılan çiftler demo senaryolarını kapsar', () {
    expect(pairs, [
      ('n01', 'n04'),
      ('n01', 'n06'),
      ('n01', 'n13'),
      ('n07', 'n11'),
      ('n03', 'n10'),
      ('n02', 'n05'),
    ]);
  });

  test('engel sayısı: merdivenli bölüm 1 sayılır, bordür tek tek', () {
    final e = {for (final x in graph.edges) x.id: x};
    expect(obstacleCount([e['e03']!]), 1); // 12 basamak = 1 engel
    expect(obstacleCount([e['e08']!]), 3); // 2 bordür + kesintili yüzey
    expect(obstacleCount([e['e10']!, e['e12']!]), 2); // araç + dik eğim
    expect(obstacleCount([e['e01']!]), 0);
  });

  group('Toplu analiz (varsayılan katsayılar)', () {
    final a = RouteAnalysis.run(graph, pairs, const RouteCostSettings());

    test('merdivenli kestirme: erişilebilir 110 m uzun, 1 engel az', () {
      final r = pair(a, 'n01', 'n04');
      expect(r.found, isTrue);
      expect(r.shortestDistance, 180);
      expect(r.shortestObstacles, 2); // bordür + merdiven
      expect(r.accessibleDistance, 290);
      expect(r.accessibleObstacles, 1); // bordür
      expect(r.distanceDifference, 110);
      expect(r.obstacleDifference, -1);
      expect(r.sameRoute, isFalse);
    });

    test('ulaşılamayan hedef: rota yok, sayılar boş', () {
      final r = pair(a, 'n01', 'n13');
      expect(r.found, isFalse);
      expect(r.failureMessage, isNotEmpty);
      expect(r.distanceDifference, isNull);
      expect(r.obstacleDifference, isNull);
      expect(r.sameRoute, isFalse);
    });

    test('tek seçenekli yolda iki algoritma aynı rotayı bulur', () {
      expect(pair(a, 'n07', 'n11').sameRoute, isTrue);
      expect(pair(a, 'n02', 'n05').sameRoute, isTrue);
      expect(pair(a, 'n01', 'n06').sameRoute, isTrue);
    });

    test('özet: ortalamalar yalnızca bulunan çiftler üzerinden', () {
      final s = a.summary;
      expect(s.pairCount, 6);
      expect(s.foundCount, 5);
      expect(s.notFoundCount, 1);
      expect(s.sameRouteCount, 3);
      // (110 + 0 + 0 + 135 + 0) / 5
      expect(s.averageDistanceDifference, closeTo(49, 1e-9));
      // (-1 + 0 + 0 - 2 + 0) / 5
      expect(s.averageObstacleDifference, closeTo(-0.6, 1e-9));
    });

    test('hiç rota bulunamazsa ortalama yok', () {
      final none = RouteAnalysis.run(graph, [
        ('n01', 'n13'),
      ], const RouteCostSettings());
      expect(none.summary.averageDistanceDifference, isNull);
      expect(none.summary.notFoundCount, 1);
    });

    test('döküm toplamı erişilebilir rotanın maliyetine eşit', () {
      final r = pair(a, 'n01', 'n04');
      final items = routeBreakdown(r.accessible, a.settings);
      expect(items.map((b) => b.edge.id), ['e01', 'e02', 'e04', 'e05', 'e06']);
      expect(
        items.fold<double>(0, (s, b) => s + b.total),
        305,
      ); // 290 + 15 bordür
      expect(r.accessible.totalCost, 305);
      expect(items.fold<double>(0, (s, b) => s + b.length), 290);
    });
  });

  test('katsayı değişince sonuç değişir: merdiven cezası 0 ise kestirme '
      'erişilebilir rotaya da girer', () {
    final a = RouteAnalysis.run(
      graph,
      pairs,
      const RouteCostSettings(stairPenalty: 0),
    );
    final r = pair(a, 'n01', 'n04');
    expect(r.sameRoute, isTrue);
    expect(r.distanceDifference, 0);
    expect(a.summary.sameRouteCount, 5); // n03→n10 da merdivenden geçer
  });

  test('en kısa algoritma profilden etkilenmez (merdiven yasağı dahil)', () {
    final a = RouteAnalysis.run(graph, [
      ('n03', 'n04'),
    ], CostProfile.mobility.settings);
    final r = a.results.single;
    expect(r.shortest.edges.single.id, 'e03');
    expect(r.accessible.edges.every((e) => e.stairsCount == 0), isTrue);
  });

  group('Dışa aktarma', () {
    final a = RouteAnalysis.run(graph, pairs, const RouteCostSettings());

    test('CSV: başlık, her çift bir satır, "Demo veri" etiketi', () {
      final csv = analysisToCsv(
        a,
        profile: CostProfile.custom,
        isDemoData: true,
      );
      expect(csv, startsWith('﻿'));
      final lines = csv.substring(1).trim().split('\r\n');
      expect(lines, hasLength(1 + pairs.length));
      expect(
        lines.first,
        'baslangic_id,baslangic,hedef_id,hedef,en_kisa_mesafe_m,'
        'en_kisa_engel_sayisi,erisilebilir_mesafe_m,'
        'erisilebilir_engel_sayisi,mesafe_farki_m,engel_farki,'
        'rota_bulundu,ayni_rota,profil,veri',
      );
      expect(
        lines[1],
        'n01,Ana Giriş,n04,Mühendislik Fakültesi Girişi,180.0,2,290.0,1,'
        '110.0,-1,evet,hayir,Özel,Demo veri',
      );
      // Bulunamayan rota: sayı hücreleri boş.
      expect(lines[3], startsWith('n01,Ana Giriş,n13,'));
      expect(lines[3], contains(',,,,,,,hayir,,Özel,Demo veri'));
    });

    test('CSV: virgül ve tırnak içeren adlar tırnaklanır', () {
      final custom = parseCampusGraph(
        demoGraphJson.replaceFirst('"Ana Giriş"', r'"Ana Giriş, \"A\" kapısı"'),
      );
      final csv = analysisToCsv(
        RouteAnalysis.run(custom, [('n01', 'n02')], const RouteCostSettings()),
        profile: CostProfile.custom,
        isDemoData: false,
      );
      expect(csv, contains('n01,"Ana Giriş, ""A"" kapısı",n02'));
      expect(csv, contains('Gerçek veri'));
      expect(csv, isNot(contains('Demo veri')));
    });

    test('JSON: etiket, uyarı, katsayılar, özet ve çiftler', () {
      final json = jsonDecode(
        analysisToJson(
          a,
          profile: CostProfile.visuallyImpaired,
          isDemoData: true,
          createdAt: DateTime(2026, 12, 4, 10),
        ),
      ) as Map<String, dynamic>;
      expect(json['veri'], 'Demo veri');
      expect(json['uyari'], demoDataWarning);
      expect(json['profil'], 'Görme engelli');
      expect(json['katsayilar']['stairPenalty'], 50);
      expect(json['ozet']['ciftSayisi'], 6);
      expect(json['ozet']['rotaBulunamayanCift'], 1);
      expect(json['ozet']['ortalamaMesafeFarkiMetre'], 49.0);
      final pairsJson = json['ciftler'] as List;
      expect(pairsJson, hasLength(6));
      expect(pairsJson[0]['enKisa']['dugumler'], ['n01', 'n02', 'n03', 'n04']);
      expect(pairsJson[2]['rotaBulundu'], isFalse);
      expect(pairsJson[2]['neden'], isNotEmpty);
      expect(pairsJson[2]['erisilebilir'], isNull);
    });

    test('gerçek veride uyarı ve demo etiketi yok', () {
      final json = jsonDecode(
        analysisToJson(a, profile: CostProfile.custom, isDemoData: false),
      ) as Map<String, dynamic>;
      expect(json['veri'], 'Gerçek veri');
      expect(json.containsKey('uyari'), isFalse);
    });
  });

  test('demo graf dosyası tanınır', () {
    expect(isDemoGraphJson(demoGraphJson), isTrue);
    expect(
      isDemoGraphJson('{"isDemo": true, "nodes": [], "edges": []}'),
      isTrue,
    );
    expect(isDemoGraphJson('{"nodes": [], "edges": []}'), isFalse);
  });
}
