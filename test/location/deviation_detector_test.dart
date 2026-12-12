import 'package:engelsiz_kampus/location/deviation_detector.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  // 200 metrelik, önce kuzeye sonra doğuya giden bir rota.
  const a = GeoPoint(39.9, 32.86);
  final b = offsetPoint(a, 0, 100);
  final c = offsetPoint(b, 90, 100);

  DeviationDetector detector() => DeviationDetector(routePoints: [a, b, c]);

  final onRoute = offsetPoint(a, 0, 40);
  // Rotanın 40 metre batısı: eşik (15 m) aşılır.
  final offRoute = offsetPoint(onRoute, 270, 40);

  test('rota üzerindeki ölçüm "rotada" sayılır', () {
    final r = detector().update(fixAt(onRoute));
    expect(r.status, DeviationStatus.onRoute);
    expect(r.distanceMeters, lessThan(1));
    expect(r.nearestSegmentIndex, 0);
  });

  test('en yakın kenar ikinci kenar olabilir', () {
    final p = offsetPoint(offsetPoint(b, 90, 50), 0, 5);
    final r = detector().update(fixAt(p));
    expect(r.nearestSegmentIndex, 1);
    expect(r.distanceMeters, closeTo(5, 0.2));
  });

  test('tek hatalı ölçüm yok sayılır, sayaç rotaya dönünce sıfırlanır', () {
    final d = detector();
    expect(d.update(fixAt(onRoute)).status, DeviationStatus.onRoute);
    final jump = d.update(fixAt(offRoute));
    expect(jump.status, DeviationStatus.suspected);
    expect(jump.consecutiveOffRoute, 1);
    expect(d.update(fixAt(onRoute)).status, DeviationStatus.onRoute);
    expect(d.consecutiveOffRoute, 0);
    // İki uzak ölçüm daha: hâlâ sapma değil, çünkü seri bozuldu.
    d.update(fixAt(offRoute));
    expect(d.update(fixAt(offRoute)).status, DeviationStatus.suspected);
  });

  test('art arda 3 uzak ölçüm sapma kabul edilir', () {
    final d = detector();
    expect(d.update(fixAt(offRoute)).status, DeviationStatus.suspected);
    expect(d.update(fixAt(offRoute)).status, DeviationStatus.suspected);
    expect(d.update(fixAt(offRoute)).status, DeviationStatus.deviated);
    expect(d.update(fixAt(offRoute)).status, DeviationStatus.deviated);
  });

  test('doğruluk 20 metreden kötüyse karar verilmez, sayaç değişmez', () {
    final d = detector();
    d.update(fixAt(offRoute));
    d.update(fixAt(offRoute));
    final poor = d.update(fixAt(offRoute, accuracy: 35));
    expect(poor.status, DeviationStatus.unreliable);
    expect(poor.consecutiveOffRoute, 2);
    // Kötü ölçüm rotadaymış gibi görünse de sayacı sıfırlamaz.
    expect(
      d.update(fixAt(onRoute, accuracy: 50)).status,
      DeviationStatus.unreliable,
    );
    expect(d.consecutiveOffRoute, 2);
    expect(d.update(fixAt(offRoute)).status, DeviationStatus.deviated);
  });

  test('doğruluğu bilinmeyen ölçümle de karar verilmez', () {
    final d = detector();
    for (var i = 0; i < 5; i++) {
      expect(
        d.update(fixAt(offRoute, accuracy: null)).status,
        DeviationStatus.unreliable,
      );
    }
    expect(d.consecutiveOffRoute, 0);
  });

  test('tam 20 metre doğruluk kabul edilir', () {
    final d = detector();
    expect(
      d.update(fixAt(offRoute, accuracy: 20)).status,
      DeviationStatus.suspected,
    );
  });

  test('reset sayacı sıfırlar', () {
    final d = detector();
    d.update(fixAt(offRoute));
    d.update(fixAt(offRoute));
    d.reset();
    expect(d.update(fixAt(offRoute)).status, DeviationStatus.suspected);
  });
}
