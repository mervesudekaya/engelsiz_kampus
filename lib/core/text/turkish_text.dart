/// Türkçe metin yardımcıları: aramada harf eşleştirme ve ekranda
/// gösterilecek mesafe / süre biçimleri.
library;

/// Yürüme hızı varsayımı (metre/saniye). Tahmini süreler buna göre hesaplanır.
const double walkingSpeedMetersPerSecond = 1.2;

const _foldMap = {
  'ı': 'i',
  'İ': 'i',
  'I': 'i',
  'i': 'i',
  'ş': 's',
  'Ş': 's',
  'ğ': 'g',
  'Ğ': 'g',
  'ü': 'u',
  'Ü': 'u',
  'ö': 'o',
  'Ö': 'o',
  'ç': 'c',
  'Ç': 'c',
  'â': 'a',
  'Â': 'a',
  'î': 'i',
  'Î': 'i',
  'û': 'u',
  'Û': 'u',
};

/// Aramada karşılaştırma için metni sadeleştirir: küçük harfe çevirir ve
/// Türkçe harfleri Latin karşılıklarına indirger. Böylece "kutuphane",
/// "KÜTÜPHANE" ve "Kütüphane" aynı sonucu verir; ı/i ve İ/I farkı da yok sayılır.
String normalizeForSearch(String text) {
  final buffer = StringBuffer();
  for (final char in text.trim().split('')) {
    buffer.write(_foldMap[char] ?? char.toLowerCase());
  }
  // Birden çok boşluğu teke indir.
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ');
}

/// [query] boşsa her şey eşleşir; değilse sadeleştirilmiş [text] içinde
/// sadeleştirilmiş [query] aranır.
bool matchesSearch(String text, String query) {
  final q = normalizeForSearch(query);
  return q.isEmpty || normalizeForSearch(text).contains(q);
}

/// "180 metre" gibi; ekran okuyucunun "m" kısaltmasını yanlış okumaması
/// için birim açık yazılır.
String formatMeters(double meters) => '${meters.round()} metre';

/// Saniyede 1,2 metre yürüme hızıyla tahmini süre, ör. "yaklaşık 3 dakika".
String formatWalkingTime(double meters) {
  final seconds = meters / walkingSpeedMetersPerSecond;
  if (seconds < 60) return '1 dakikadan az';
  return 'yaklaşık ${(seconds / 60).round()} dakika';
}

/// ["a", "b", "c"] -> "a, b ve c".
String joinTurkish(List<String> parts) {
  if (parts.isEmpty) return '';
  if (parts.length == 1) return parts.single;
  return '${parts.sublist(0, parts.length - 1).join(', ')} ve ${parts.last}';
}
