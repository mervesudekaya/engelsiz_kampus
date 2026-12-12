import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../guidance/haptic_service.dart';
import '../../guidance/tts_service.dart';
import '../../location/location_service.dart';

/// Gerçek GPS. Testlerde [SimulatedLocationService] ile değiştirilir.
final locationServiceProvider = Provider<LocationService>((ref) {
  final service = GpsLocationService();
  ref.onDispose(service.dispose);
  return service;
});

/// Uygulama genelinde tek ses kuyruğu: iki ekran aynı anda konuşmasın.
final ttsServiceProvider = Provider<TtsService>((ref) {
  final service = TtsService(FlutterTtsEngine());
  ref.onDispose(service.dispose);
  return service;
});

final hapticServiceProvider = Provider<HapticService>(
  (ref) => HapticService(PluginVibrator()),
);
