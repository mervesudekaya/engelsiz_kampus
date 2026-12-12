import 'dart:math' as math;

import 'package:engelsiz_kampus/core/data/campus_graph_provider.dart';
import 'package:engelsiz_kampus/features/simulation/route_simulator.dart';
import 'package:engelsiz_kampus/guidance/guidance_engine.dart';
import 'package:engelsiz_kampus/guidance/haptic_service.dart';
import 'package:engelsiz_kampus/guidance/instruction_generator.dart';
import 'package:engelsiz_kampus/guidance/tts_service.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:engelsiz_kampus/models/campus_graph.dart';
import 'package:engelsiz_kampus/routing/route_cost.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart' show demoGraphJson;

/// Motoru sahte konum, sahte ses ve sahte saatle kurar.
class Harness {
  final FakeAsync async;
  final CampusGraph graph = parseCampusGraph(demoGraphJson);
  final speech = FakeSpeechEngine();
  final vibrator = FakeVibrator();
  final location = SimulatedLocationService();
  final DateTime _t0 = DateTime(2026, 12, 4, 10);
  late final TtsService tts;
  late final GuidanceEngine engine;

  Harness(this.async, {String start = 'n01', String target = 'n04'}) {
    DateTime now() => _t0.add(async.elapsed);
    tts = TtsService(speech, now: now);
    engine = GuidanceEngine(
      graph: graph,
      startNodeId: start,
      targetNodeId: target,
      edgeCost: accessibleCost,
      location: location,
      tts: tts,
      haptics: HapticService(vibrator),
      now: now,
    );
  }

  GeoPoint node(String id) => graph.nodes[id]!.point;

  /// Konum gönderir; her ölçüm arasında 1 saniye geçer.
  void send(GeoPoint p, {double? accuracy = 5, double? heading}) {
    async.elapse(const Duration(seconds: 1));
    location.emit(fixAt(p, accuracy: accuracy, heading: heading));
    async.flushMicrotasks();
  }

  String get lastSpoken => speech.spoken.last;
  List<String> get spoken => speech.spoken;
}

void main() {
  test('başlarken ilk talimatı söyler', () {
    fakeAsync((async) {
      final h = Harness(async)..engine.start();
      async.flushMicrotasks();
      expect(h.engine.status, GuidanceStatus.navigating);
      expect(h.engine.nextNodeIndex, 1);
      expect(
        h.spoken.single,
        startsWith('Ana Giriş noktasından yola çıkın. Güvenlik Kavşağı'),
      );
      expect(h.engine.nextInstruction, 'Güvenlik Kavşağı: düz ilerleyin');
      expect(h.engine.remainingMeters, 290);
      h.engine.dispose();
    });
  });

  test('yön biliniyorsa başlangıçta sıradaki noktanın saat yönünü söyler', () {
    fakeAsync((async) {
      final h = Harness(async);
      // Kullanıcı Ana Giriş'te doğuya bakıyor; Güvenlik Kavşağı yaklaşık
      // 17 derecede (kuzey-kuzeydoğu): göreli -73 derece = saat 10.
      h.location.emit(fixAt(h.node('n01'), heading: 90));
      h.engine.start();
      async.flushMicrotasks();
      expect(h.spoken.single, endsWith('Sıradaki nokta saat 10 yönünde.'));
      h.engine.dispose();
    });
  });

  test('sıradaki düğüme 10 metreden yakın olunca talimat verir', () {
    fakeAsync((async) {
      final h = Harness(async)..engine.start();
      final n02 = h.node('n02');
      h.send(offsetPoint(n02, 200, 15));
      expect(h.engine.nextNodeIndex, 1, reason: '15 metre: henüz değil');

      h.send(offsetPoint(n02, 200, 8));
      expect(h.engine.nextNodeIndex, 2);
      expect(h.lastSpoken, startsWith('Güvenlik Kavşağı noktasında'));
      expect(h.lastSpoken, contains('Bordüre dikkat edin.'));
      expect(h.vibrator.patterns.last, HapticPattern.general.pattern);
      h.engine.dispose();
    });
  });

  test('varış eşiği ayarlanabilir', () {
    fakeAsync((async) {
      final h = Harness(async);
      final engine = GuidanceEngine(
        graph: h.graph,
        startNodeId: 'n01',
        targetNodeId: 'n04',
        edgeCost: accessibleCost,
        location: h.location,
        tts: h.tts,
        haptics: HapticService(h.vibrator),
        config: const GuidanceConfig(arrivalThresholdMeters: 20),
      )..start();
      h.send(offsetPoint(h.node('n02'), 200, 15));
      expect(engine.nextNodeIndex, 2);
      engine.dispose();
    });
  });

  test('GPS doğruluğu düşükken düğüme varış kararı verilmez', () {
    fakeAsync((async) {
      final h = Harness(async)..engine.start();
      h.send(h.node('n02'), accuracy: 30);
      expect(h.engine.nextNodeIndex, 1);
      expect(h.engine.isAccuracyLow, isTrue);
      expect(h.lastSpoken, startsWith('Konum doğruluğu düşük.'));

      h.send(h.node('n02'), accuracy: 5);
      expect(h.engine.isAccuracyLow, isFalse);
      expect(h.engine.nextNodeIndex, 2);
      h.engine.dispose();
    });
  });

  group('Sapma ve yeniden rota', () {
    late GeoPoint offRoute;
    late GeoPoint onRoute;

    Harness setUpHarness(FakeAsync async) {
      final h = Harness(async)..engine.start();
      // Ana Giriş - Güvenlik Kavşağı kenarının ortası ve 40 m batısı.
      final a = h.node('n01');
      onRoute = offsetPoint(a, bearingDegrees(a, h.node('n02')), 25);
      offRoute = offsetPoint(onRoute, 270, 40);
      return h;
    }

    test('tek hatalı ölçüm yeniden rota hesaplatmaz', () {
      fakeAsync((async) {
        final h = setUpHarness(async);
        h.send(onRoute);
        h.send(offRoute);
        h.send(onRoute);
        h.send(offRoute);
        h.send(onRoute);
        expect(h.engine.rerouteCount, 0);
        expect(h.engine.isOffRoute, isFalse);
        expect(h.spoken.where((s) => s.contains('Rotadan çıktınız')), isEmpty);
        h.engine.dispose();
      });
    });

    test(
      'art arda 3 uzak ölçümde sapma bildirir ve rota yeniden hesaplanır',
      () {
        fakeAsync((async) {
          final h = setUpHarness(async);
          h.send(offRoute);
          h.send(offRoute);
          expect(h.engine.rerouteCount, 0);
          h.send(offRoute);
          expect(h.engine.rerouteCount, 1);
          expect(
            h.spoken,
            contains('Rotadan çıktınız. Yeni rota hesaplanıyor.'),
          );
          expect(
            h.vibrator.patterns,
            contains(HapticPattern.deviation.pattern),
          );
          expect(h.lastSpoken, startsWith('Yeni rota hesaplandı.'));
          // Yeni rotada kullanıcının bulunduğu yer de var: yerinde durmak
          // yeni bir sapma sayılmaz.
          h.send(offRoute);
          h.send(offRoute);
          h.send(offRoute);
          expect(h.engine.isOffRoute, isFalse);
          expect(h.engine.rerouteCount, 1);
          h.engine.dispose();
        });
      },
    );

    test('yeniden hesaplama en fazla 15 saniyede bir yapılır', () {
      fakeAsync((async) {
        final h = setUpHarness(async);
        for (var i = 0; i < 3; i++) {
          h.send(offRoute);
        }
        expect(h.engine.rerouteCount, 1);

        // Yeni rotadan da hemen uzaklaş: 3 ölçüm (3 sn) sonra sapma var
        // ama 15 saniye dolmadığı için hesaplama bekler.
        final further = offsetPoint(offRoute, 270, 60);
        for (var i = 0; i < 3; i++) {
          h.send(further);
        }
        expect(h.engine.isOffRoute, isTrue);
        expect(h.engine.reroutePending, isTrue);
        expect(h.engine.rerouteCount, 1);

        async.elapse(const Duration(seconds: 11));
        expect(h.engine.rerouteCount, 1);
        async.elapse(const Duration(seconds: 1));
        expect(h.engine.rerouteCount, 2);
        h.engine.dispose();
      });
    });

    test('bekleyen hesaplamadan önce rotaya dönülürse iptal edilir', () {
      fakeAsync((async) {
        final h = setUpHarness(async);
        for (var i = 0; i < 3; i++) {
          h.send(offRoute);
        }
        final further = offsetPoint(offRoute, 270, 60);
        for (var i = 0; i < 3; i++) {
          h.send(further);
        }
        expect(h.engine.reroutePending, isTrue);
        h.send(offRoute);
        expect(h.engine.reroutePending, isFalse);
        expect(h.lastSpoken, 'Rotaya geri döndünüz.');
        async.elapse(const Duration(seconds: 30));
        expect(h.engine.rerouteCount, 1);
        h.engine.dispose();
      });
    });
  });

  test('önündeki yol kapanınca kapalı yolu kullanmayan yeni rota bulunur', () {
    fakeAsync((async) {
      final h = Harness(async)..engine.start();
      h.send(h.node('n02'));
      h.send(h.node('n03'));
      expect(h.engine.route!.edges.map((e) => e.id), contains('e05'));
      expect(h.engine.closeEdge('e05'), isTrue);
      async.flushMicrotasks();
      expect(
        h.spoken,
        contains('Önünüzdeki yol kapatıldı. Yeni rota hesaplanıyor.'),
      );
      expect(h.engine.rerouteCount, 1);
      expect(h.engine.route!.edges.map((e) => e.id), isNot(contains('e05')));
      h.engine.dispose();
    });
  });

  test('hedefe yol kalmazsa kritik uyarı verir', () {
    fakeAsync((async) {
      final h = Harness(async, start: 'n05', target: 'n03')..engine.start();
      h.send(h.node('n05'));
      // Kütüphane'nin tek açık bağlantısı e07.
      h.engine.closeEdge('e07');
      async.flushMicrotasks();
      expect(h.engine.status, GuidanceStatus.noRoute);
      expect(h.lastSpoken, contains('yardım isteyin'));
      h.engine.dispose();
    });
  });

  test('duraklatınca konum talimat üretmez, devam edince sürer', () {
    fakeAsync((async) {
      final h = Harness(async)..engine.start();
      h.engine.pause();
      h.send(h.node('n02'));
      expect(h.engine.nextNodeIndex, 1);
      h.engine.resume();
      h.send(h.node('n02'));
      expect(h.engine.nextNodeIndex, 2);
      h.engine.dispose();
    });
  });

  group('Simülasyon gerçek motoru sürer', () {
    test('rota boyunca yürüyerek hedefe varır', () {
      fakeAsync((async) {
        final h = Harness(async);
        final sim = RouteSimulator(
          location: h.location,
          engine: h.engine,
          startPoint: h.node('n01'),
          random: math.Random(1),
          now: () => DateTime(2026),
        );
        h.engine.start();
        sim.setSpeed(2);
        for (
          var i = 0;
          i < 300 && h.engine.status != GuidanceStatus.arrived;
          i++
        ) {
          sim.step();
          async.flushMicrotasks();
        }
        expect(h.engine.status, GuidanceStatus.arrived);
        expect(h.lastSpoken, startsWith('Hedefe yaklaştınız: Mühendislik'));
        expect(h.vibrator.patterns.last, HapticPattern.arrival.pattern);
        // Her ara düğüm için bir talimat verildi.
        for (final name in [
          'Güvenlik Kavşağı',
          'Merkez Meydan',
          'Rampa Başı',
          'Alt Avlu',
        ]) {
          expect(
            h.spoken.any((s) => s.startsWith('$name noktasında')),
            isTrue,
            reason: name,
          );
        }
        h.engine.dispose();
        sim.dispose();
      });
    });

    test('sapma oluşturulunca motor yeniden rota bulur ve yine varılır', () {
      fakeAsync((async) {
        final h = Harness(async);
        final sim = RouteSimulator(
          location: h.location,
          engine: h.engine,
          startPoint: h.node('n01'),
          random: math.Random(2),
          now: () => DateTime(2026),
        );
        h.engine.start();
        sim.setSpeed(5);
        for (var i = 0; i < 3; i++) {
          sim.step();
        }
        sim.createDeviation();
        for (
          var i = 0;
          i < 400 && h.engine.status != GuidanceStatus.arrived;
          i++
        ) {
          async.elapse(const Duration(seconds: 1));
          sim.step();
          async.flushMicrotasks();
        }
        expect(h.engine.rerouteCount, greaterThanOrEqualTo(1));
        expect(h.spoken, contains('Rotadan çıktınız. Yeni rota hesaplanıyor.'));
        expect(h.engine.status, GuidanceStatus.arrived);
        h.engine.dispose();
        sim.dispose();
      });
    });

    test('GPS doğruluğu düşürülünce motor karar vermez', () {
      fakeAsync((async) {
        final h = Harness(async);
        final sim = RouteSimulator(
          location: h.location,
          engine: h.engine,
          startPoint: h.node('n01'),
          random: math.Random(3),
        );
        h.engine.start();
        sim.setLowAccuracy(true);
        sim.skipToNextNode();
        async.flushMicrotasks();
        expect(h.engine.isAccuracyLow, isTrue);
        expect(h.engine.nextNodeIndex, 1);
        sim.setLowAccuracy(false);
        async.flushMicrotasks();
        expect(h.engine.nextNodeIndex, 2);
        h.engine.dispose();
        sim.dispose();
      });
    });

    test('yol kapatma motoru yeni rotaya geçirir', () {
      fakeAsync((async) {
        final h = Harness(async);
        final sim = RouteSimulator(
          location: h.location,
          engine: h.engine,
          startPoint: h.node('n01'),
          random: math.Random(4),
        );
        h.engine.start();
        sim.skipToNextNode(); // n02; sıradaki düğüm n03
        async.flushMicrotasks();
        final version = h.engine.routeVersion;
        // Henüz girilmemiş yol, yani sıradaki düğümden (n03) sonraki kapatılır.
        expect(sim.closeRoad(), 'Yol kapatıldı: Merkez Meydan – Rampa Başı.');
        expect(h.engine.routeVersion, greaterThan(version));
        expect(h.engine.route!.edges.map((e) => e.id), isNot(contains('e04')));
        h.engine.dispose();
        sim.dispose();
      });
    });
  });

  test('Maneuver açıklamaları güvenlik iddiası içermez', () {
    for (final m in Maneuver.values) {
      expect(m.phrase, isNot(contains('güvenli')));
    }
  });
}
