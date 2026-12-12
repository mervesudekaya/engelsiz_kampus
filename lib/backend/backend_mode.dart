import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Uygulamanın hangi arka uçla çalıştığı.
enum BackendMode {
  /// Firebase yapılandırılmış ve başlatıldı.
  firebase,

  /// Firebase yok (yapılandırma dosyası yok ya da başlatılamadı) veya
  /// DEMO_MODE ile zorlandı. Bildirim ve yardım akışı yalnızca bu telefonda,
  /// sahte yerel servislerle çalışır; gerçek kişilere hiçbir şey gitmez.
  demo;

  bool get isDemo => this == demo;
}

/// main() içinde [initializeBackend] sonucuyla değiştirilir. Testlerde
/// varsayılan demo modudur.
final backendModeProvider = Provider<BackendMode>((ref) => BackendMode.demo);

/// Firebase'i başlatmayı dener.
///
/// API anahtarları koda gömülmez: Android'de android/app/google-services.json,
/// iOS'ta ios/Runner/GoogleService-Info.plist dosyasından okunur (ikisi de
/// .gitignore'da). Dosya yoksa ya da platform desteklenmiyorsa demo moduna
/// düşülür; `--dart-define=DEMO_MODE=true` ile demo modu zorlanabilir.
Future<BackendMode> initializeBackend() async {
  if (const bool.fromEnvironment('DEMO_MODE')) return BackendMode.demo;
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return BackendMode.demo;
  }
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 10));
    return BackendMode.firebase;
  } catch (e) {
    debugPrint('Firebase başlatılamadı, demo modunda devam: $e');
    return BackendMode.demo;
  }
}
