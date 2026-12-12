import 'package:engelsiz_kampus/core/data/campus_graph_provider.dart';
import 'package:engelsiz_kampus/guidance/haptic_service.dart';
import 'package:engelsiz_kampus/guidance/where_am_i.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart' show demoGraphJson;

void main() {
  group('Titreşim', () {
    test('desenler: kısa, iki kısa, uzun, iki uzun', () async {
      final vibrator = FakeVibrator();
      final haptics = HapticService(vibrator);
      for (final p in HapticPattern.values) {
        await haptics.play(p);
      }
      expect(vibrator.patterns, [
        [0, 120],
        [0, 120, 150, 120],
        [0, 800],
        [0, 600, 250, 600],
      ]);
    });

    test('titreşimi olmayan cihazda hiçbir şey yapmaz', () async {
      final vibrator = FakeVibrator(available: false);
      await HapticService(vibrator).play(HapticPattern.turn);
      expect(vibrator.patterns, isEmpty);
    });

    test('eklenti hata verirse hata fırlatmaz', () async {
      final haptics = HapticService(ThrowingVibrator());
      await expectLater(haptics.play(HapticPattern.arrival), completes);
      await expectLater(haptics.play(HapticPattern.general), completes);
    });
  });

  group('Neredeyim?', () {
    final graph = parseCampusGraph(demoGraphJson);
    // Merkez Meydan (n03) düğümünün 20 metre doğusu.
    final nearSquare = offsetPoint(const GeoPoint(39.90120, 32.86040), 90, 20);

    test(
      'doğruluk iyiyse en yakın noktayı, mesafeyi ve yer işaretini söyler',
      () {
        final a = describeWhereAmI(graph, fixAt(nearSquare, accuracy: 5));
        expect(a.reliable, isTrue);
        expect(a.nearestNode!.id, 'n03');
        expect(
          a.text,
          'En yakın kayıtlı nokta Merkez Meydan, yaklaşık 20 metre uzaklıkta. '
          'Yer işareti: Ortada süs havuzu, su sesi duyulur.',
        );
      },
    );

    test('yön biliniyorsa saat yönünü ekler', () {
      // Kuzeye bakan kullanıcının batısında (solunda) kalır.
      final a = describeWhereAmI(
        graph,
        fixAt(nearSquare, accuracy: 5, heading: 0),
      );
      expect(a.text, contains('uzaklıkta, saat 9 yönünde.'));
    });

    test('doğruluk düşükse kesin konuşmaz', () {
      final a = describeWhereAmI(
        graph,
        fixAt(nearSquare, accuracy: 40, heading: 0),
      );
      expect(a.reliable, isFalse);
      expect(
        a.text,
        startsWith(
          'Konumunuz kesin belirlenemiyor, en yakın kayıtlı nokta '
          'Merkez Meydan olabilir',
        ),
      );
      expect(a.text, isNot(contains('saat')));
    });

    test('konum yoksa alınamadığını söyler', () {
      expect(
        describeWhereAmI(graph, null).text,
        startsWith('Konumunuz alınamadı.'),
      );
    });

    test('başlangıç seçimi: yakın ve doğruysa düğümü verir', () {
      final fix = fixAt(nearSquare);
      expect(startNodeFromFix(fix, describeWhereAmI(graph, fix)).nodeId, 'n03');
      final poor = fixAt(nearSquare, accuracy: 50);
      final r = startNodeFromFix(poor, describeWhereAmI(graph, poor));
      expect(r.nodeId, isNull);
      expect(r.message, contains('listeden seçin'));
    });
  });
}
