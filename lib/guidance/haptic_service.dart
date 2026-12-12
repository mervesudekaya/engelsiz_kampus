import 'package:flutter/foundation.dart';
import 'package:vibration/vibration.dart';

/// Titreşim desenleri. Desen = [bekle, titre, bekle, titre, ...] (ms).
enum HapticPattern {
  /// Tek kısa titreşim: genel bildirim.
  general([0, 120]),

  /// İki kısa titreşim: dönüş.
  turn([0, 120, 150, 120]),

  /// Tek uzun titreşim: rotadan sapma.
  deviation([0, 800]),

  /// İki uzun titreşim: varış.
  arrival([0, 600, 250, 600]);

  final List<int> pattern;

  const HapticPattern(this.pattern);
}

/// Asıl titreşimi yapan katman. Testlerde sahtesi kullanılır.
abstract class Vibrator {
  Future<bool> hasVibrator();
  Future<void> vibrate(List<int> pattern);
}

class PluginVibrator implements Vibrator {
  @override
  Future<bool> hasVibrator() => Vibration.hasVibrator();

  @override
  Future<void> vibrate(List<int> pattern) =>
      Vibration.vibrate(pattern: pattern);
}

/// Titreşimli geri bildirim. Cihazda titreşim yoksa veya eklenti hata
/// verirse sessizce hiçbir şey yapmaz; navigasyon titreşime bağlı değildir.
class HapticService {
  final Vibrator _vibrator;
  bool? _available;

  /// Ayarlardan kapatılabilir.
  bool enabled;

  HapticService(this._vibrator, {this.enabled = true});

  Future<void> play(HapticPattern pattern) async {
    if (!enabled) return;
    try {
      _available ??= await _vibrator.hasVibrator();
      if (_available != true) return;
      await _vibrator.vibrate(pattern.pattern);
    } catch (e) {
      // Titreşim yoksa ya da eklenti bu platformda yoksa sorun değil.
      _available = false;
      debugPrint('Titreşim kullanılamıyor: $e');
    }
  }
}
