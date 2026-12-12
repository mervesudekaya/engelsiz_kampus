import 'package:engelsiz_kampus/core/text/turkish_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeForSearch', () {
    test('Türkçe harfler Latin karşılıklarına iner', () {
      expect(normalizeForSearch('KÜTÜPHANE'), 'kutuphane');
      expect(normalizeForSearch('Işık'), 'isik');
      expect(normalizeForSearch('İstanbul'), 'istanbul');
      expect(normalizeForSearch('Şöğüç'), 'soguc');
    });

    test('boşlukları sadeleştirir', () {
      expect(normalizeForSearch('  Ana   Giriş '), 'ana giris');
    });
  });

  test('matchesSearch ı/i, ş/s farkını yok sayar', () {
    const name = 'Mühendislik Fakültesi Girişi';
    expect(matchesSearch(name, 'muhendislik'), isTrue);
    expect(matchesSearch(name, 'FAKULTESI GIRISI'), isTrue);
    expect(matchesSearch(name, 'fakültesı'), isTrue);
    expect(matchesSearch(name, 'kütüphane'), isFalse);
    expect(matchesSearch(name, '   '), isTrue);
  });

  test('mesafe ve süre biçimleri', () {
    expect(formatMeters(179.6), '180 metre');
    // 180 m / 1,2 m/sn = 150 sn = 2,5 dk -> 3 dk
    expect(formatWalkingTime(180), 'yaklaşık 3 dakika');
    expect(formatWalkingTime(30), '1 dakikadan az');
  });

  test('joinTurkish', () {
    expect(joinTurkish([]), '');
    expect(joinTurkish(['a']), 'a');
    expect(joinTurkish(['a', 'b', 'c']), 'a, b ve c');
  });
}
