import 'package:engelsiz_kampus/guidance/tts_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  late DateTime now;
  DateTime clock() => now;

  setUp(() => now = DateTime(2026, 12, 4, 10));

  group('Tekrar önleme', () {
    test('aynı cümle 10 saniye içinde ikinci kez okunmaz', () async {
      final engine = FakeSpeechEngine();
      final tts = TtsService(engine, now: clock);

      expect(tts.speak('Sağa dönün.'), isTrue);
      await pumpEventQueue();
      now = now.add(const Duration(seconds: 9));
      expect(tts.speak('Sağa dönün.'), isFalse);
      await pumpEventQueue();
      expect(engine.spoken, ['Sağa dönün.']);
    });

    test('10 saniye geçince yeniden okunur', () async {
      final engine = FakeSpeechEngine();
      final tts = TtsService(engine, now: clock);

      tts.speak('Sağa dönün.');
      await pumpEventQueue();
      now = now.add(const Duration(seconds: 10));
      expect(tts.speak('Sağa dönün.'), isTrue);
      await pumpEventQueue();
      expect(engine.spoken, ['Sağa dönün.', 'Sağa dönün.']);
    });

    test('büyük/küçük harf ve boşluk farkı aynı cümle sayılır', () async {
      final engine = FakeSpeechEngine();
      final tts = TtsService(engine, now: clock);
      tts.speak('Bordüre dikkat edin.');
      await pumpEventQueue();
      expect(tts.speak('  bordüre   dikkat edin. '), isFalse);
    });

    test('kuyrukta bekleyen cümle ikinci kez eklenmez', () async {
      final engine = FakeSpeechEngine(holdSpeech: true);
      final tts = TtsService(engine, now: clock);
      tts.speak('Birinci.');
      await pumpEventQueue();
      expect(tts.speak('İkinci.'), isTrue);
      expect(tts.speak('İkinci.'), isFalse);
      expect(tts.pending, ['İkinci.']);
    });

    test('farklı cümleler hemen arka arkaya okunabilir', () async {
      final engine = FakeSpeechEngine();
      final tts = TtsService(engine, now: clock);
      tts.speak('Bir.');
      tts.speak('İki.');
      await pumpEventQueue();
      expect(engine.spoken, ['Bir.', 'İki.']);
    });

    test('force ile kullanıcının istediği okuma kurala takılmaz', () async {
      final engine = FakeSpeechEngine();
      final tts = TtsService(engine, now: clock);
      tts.speak('Neredeyim cevabı.');
      await pumpEventQueue();
      expect(tts.speak('Neredeyim cevabı.', force: true), isTrue);
      await pumpEventQueue();
      expect(engine.spoken, hasLength(2));
    });
  });

  group('Son talimatı tekrar et', () {
    test('son talimatı 10 saniye dolmadan da yeniden okur', () async {
      final engine = FakeSpeechEngine();
      final tts = TtsService(engine, now: clock);
      expect(tts.repeatLast(), isFalse);

      tts.speak('Meydan noktasında sağa dönün.', priority: SpeechPriority.turn);
      await pumpEventQueue();
      expect(tts.repeatLast(), isTrue);
      await pumpEventQueue();
      expect(engine.spoken, [
        'Meydan noktasında sağa dönün.',
        'Meydan noktasında sağa dönün.',
      ]);
    });

    test('bilgi cümlesi yerine son yönlendirmeyi tekrarlar', () async {
      final engine = FakeSpeechEngine();
      final tts = TtsService(engine, now: clock);
      tts.speak('Sola dönün.', priority: SpeechPriority.turn);
      tts.speak('Konum doğruluğu düzeldi.');
      await pumpEventQueue();
      tts.repeatLast();
      await pumpEventQueue();
      expect(engine.spoken.last, 'Sola dönün.');
    });
  });

  group('Öncelik', () {
    test(
      'kuyrukta öncelikli olan önce okunur: kritik > sapma > dönüş > bilgi',
      () async {
        final engine = FakeSpeechEngine(holdSpeech: true);
        final tts = TtsService(engine, now: clock);
        tts.speak('Şu an okunan.', priority: SpeechPriority.critical);
        await pumpEventQueue();
        tts.speak('bilgi', priority: SpeechPriority.info);
        tts.speak('dönüş', priority: SpeechPriority.turn);
        tts.speak('sapma', priority: SpeechPriority.deviation);
        tts.speak('kritik', priority: SpeechPriority.critical);
        tts.speak('dönüş 2', priority: SpeechPriority.turn);
        expect(tts.pending, ['kritik', 'sapma', 'dönüş', 'dönüş 2', 'bilgi']);

        for (var i = 0; i < 5; i++) {
          engine.finishCurrent();
          await pumpEventQueue();
        }
        expect(engine.spoken, [
          'Şu an okunan.',
          'kritik',
          'sapma',
          'dönüş',
          'dönüş 2',
          'bilgi',
        ]);
      },
    );

    test('daha öncelikli cümle okunanı keser', () async {
      final engine = FakeSpeechEngine(holdSpeech: true);
      final tts = TtsService(engine, now: clock);
      tts.speak('Uzun bir bilgi cümlesi.', priority: SpeechPriority.info);
      await pumpEventQueue();
      tts.speak('Rotadan çıktınız.', priority: SpeechPriority.deviation);
      await pumpEventQueue();
      expect(engine.stopCount, 1);
      expect(engine.spoken.last, 'Rotadan çıktınız.');
    });

    test('eşit veya düşük öncelik okunanı kesmez', () async {
      final engine = FakeSpeechEngine(holdSpeech: true);
      final tts = TtsService(engine, now: clock);
      tts.speak('Sağa dönün.', priority: SpeechPriority.turn);
      await pumpEventQueue();
      tts.speak('Sola dönün.', priority: SpeechPriority.turn);
      tts.speak('Bilgi.', priority: SpeechPriority.info);
      await pumpEventQueue();
      expect(engine.stopCount, 0);
      expect(engine.spoken, ['Sağa dönün.']);
    });

    test('stopAll kuyruğu boşaltır', () async {
      final engine = FakeSpeechEngine(holdSpeech: true);
      final tts = TtsService(engine, now: clock);
      tts.speak('Bir.');
      await pumpEventQueue();
      tts.speak('İki.');
      await tts.stopAll();
      await pumpEventQueue();
      expect(tts.pending, isEmpty);
      expect(engine.spoken, ['Bir.']);
    });
  });
}
