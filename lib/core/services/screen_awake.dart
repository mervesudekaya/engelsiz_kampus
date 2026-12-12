import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Aktif navigasyonda ekranın kendiliğinden kapanmaması (wakelock).
/// Testlerde sahtesi kullanılır.
abstract class ScreenAwake {
  Future<void> keepOn(bool on);
}

class WakelockScreenAwake implements ScreenAwake {
  @override
  Future<void> keepOn(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (e) {
      // Eklentinin olmadığı platformda navigasyon yine çalışır.
      debugPrint('Ekran açık tutulamadı: $e');
    }
  }
}

final screenAwakeProvider = Provider<ScreenAwake>(
  (ref) => WakelockScreenAwake(),
);
