import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const origin = GeoPoint(39.9, 32.86);

  group('Haversine mesafesi', () {
    test('aynı nokta 0 metre', () {
      expect(haversineDistance(origin, origin), 0);
    });

    test('ekvatorda 1 derece boylam ≈ 111,19 km', () {
      expect(
        haversineDistance(const GeoPoint(0, 0), const GeoPoint(0, 1)),
        closeTo(111195, 1),
      );
    });

    test('1 derece enlem her yerde ≈ 111,19 km', () {
      expect(
        haversineDistance(const GeoPoint(39, 32), const GeoPoint(40, 32)),
        closeTo(111195, 1),
      );
    });

    test('simetriktir ve kısa mesafede metre hassasiyetindedir', () {
      final east100 = offsetPoint(origin, 90, 100);
      expect(haversineDistance(origin, east100), closeTo(100, 0.01));
      expect(
        haversineDistance(east100, origin),
        closeTo(haversineDistance(origin, east100), 1e-9),
      );
    });

    test('demo verisinde Ana Giriş - Güvenlik Kavşağı yaklaşık 57 metre', () {
      // Demo kenar uzunluğu 60 metre; koordinatlar bununla tutarlı olmalı.
      final d = haversineDistance(
        const GeoPoint(39.90000, 32.86000),
        const GeoPoint(39.90050, 32.86020),
      );
      expect(d, closeTo(57.9, 1));
    });
  });

  group('Yön açısı', () {
    test('kuzey 0, doğu 90, güney 180, batı 270', () {
      expect(
        bearingDegrees(origin, offsetPoint(origin, 0, 50)),
        closeTo(0, 0.01),
      );
      expect(
        bearingDegrees(origin, offsetPoint(origin, 90, 50)),
        closeTo(90, 0.01),
      );
      expect(
        bearingDegrees(origin, offsetPoint(origin, 180, 50)),
        closeTo(180, 0.01),
      );
      expect(
        bearingDegrees(origin, offsetPoint(origin, 270, 50)),
        closeTo(270, 0.01),
      );
    });

    test('kuzeydoğu yaklaşık 45 derece', () {
      expect(
        bearingDegrees(origin, offsetPoint(origin, 45, 80)),
        closeTo(45, 0.01),
      );
    });

    test('sonuç her zaman 0-360 arasında', () {
      final b = bearingDegrees(origin, offsetPoint(origin, 300, 10));
      expect(b, inInclusiveRange(0, 360));
      expect(b, closeTo(300, 0.01));
    });
  });

  group('0-360 normalizasyonu', () {
    test('negatif ve 360 üstü açılar', () {
      expect(normalizeDegrees(-90), 270);
      expect(normalizeDegrees(370), 10);
      expect(normalizeDegrees(720), 0);
      expect(normalizeDegrees(360), 0);
      expect(normalizeDegrees(-360), 0);
      expect(normalizeDegrees(45), 45);
    });

    test('açı farkı en kısa yönden, işaretli', () {
      expect(signedAngleDifference(350, 10), 20);
      expect(signedAngleDifference(10, 350), -20);
      expect(signedAngleDifference(0, 90), 90);
      expect(signedAngleDifference(0, 270), -90);
      expect(signedAngleDifference(0, 180), 180);
    });
  });

  group('Saat yönü', () {
    test('12 ileri, 3 sağ, 6 geri, 9 sol', () {
      expect(clockDirection(0), 12);
      expect(clockDirection(90), 3);
      expect(clockDirection(180), 6);
      expect(clockDirection(270), 9);
      expect(clockDirection(-90), 9);
      expect(clockDirection(-180), 6);
    });

    test('ara açılar en yakın saate yuvarlanır', () {
      expect(clockDirection(30), 1);
      expect(clockDirection(44), 1);
      expect(clockDirection(46), 2);
      expect(clockDirection(330), 11);
      expect(clockDirection(350), 12);
      expect(clockDirection(-10), 12);
      expect(clockDirection(-30), 11);
    });

    test('kuzeye bakan kullanıcı için doğudaki nokta saat 3, batıdaki 9', () {
      expect(clockDirectionTo(origin, offsetPoint(origin, 90, 30), 0), 3);
      expect(clockDirectionTo(origin, offsetPoint(origin, 270, 30), 0), 9);
      // Doğuya bakarken kuzeydeki nokta solda kalır.
      expect(clockDirectionTo(origin, offsetPoint(origin, 0, 30), 90), 9);
      // Güneye bakarken kuzeydeki nokta arkada.
      expect(clockDirectionTo(origin, offsetPoint(origin, 0, 30), 180), 6);
    });

    test('okunacak ifade', () {
      expect(clockPhrase(3), 'saat 3 yönünde');
    });
  });

  group('Doğru parçasına mesafe', () {
    final a = origin;
    final b = offsetPoint(origin, 0, 100); // 100 m kuzey

    test('parçanın 20 metre yanındaki nokta', () {
      final p = offsetPoint(offsetPoint(a, 0, 50), 90, 20);
      final proj = projectOntoSegment(p, a, b);
      expect(proj.distanceMeters, closeTo(20, 0.1));
      expect(proj.fraction, closeTo(0.5, 0.01));
    });

    test('parçanın ötesindeki nokta en yakın uca ölçülür', () {
      final p = offsetPoint(b, 0, 30);
      final proj = projectOntoSegment(p, a, b);
      expect(proj.distanceMeters, closeTo(30, 0.1));
      expect(proj.fraction, 1);
    });
  });
}
