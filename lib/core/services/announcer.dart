import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../guidance/tts_service.dart';
import 'service_providers.dart';

/// Önemli işlemlerden sonraki sesli onay ("Bildiriminiz alındı" gibi).
///
/// İki ses aynı anda konuşmasın diye tek bir yol seçilir:
/// - Ekran okuyucu (TalkBack / VoiceOver) AÇIKSA duyuruyu ekran okuyucu
///   yapar (SemanticsService); uygulamanın kendi sesi (TTS) susar.
/// - Ekran okuyucu KAPALIYSA uygulamanın sesi (TTS) okur.
///
/// Aktif navigasyon talimatları bunun dışındadır: ekran kilitliyken de
/// duyulması gerektiği için her zaman TTS ile okunur.
class Announcer {
  final TtsService tts;
  final bool Function() _screenReaderOn;
  final void Function(String message) _sendAnnouncement;

  Announcer(
    this.tts, {
    bool Function()? screenReaderOn,
    void Function(String message)? sendAnnouncement,
  }) : _screenReaderOn = screenReaderOn ?? _platformScreenReaderOn,
       _sendAnnouncement = sendAnnouncement ?? _platformAnnounce;

  /// Flutter bağlamı olmayan (saf Dart) testlerde ekran okuyucu kapalı
  /// sayılır.
  static bool _platformScreenReaderOn() {
    try {
      return WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .accessibleNavigation;
    } on FlutterError {
      return false;
    }
  }

  static void _platformAnnounce(String message) {
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    if (view == null) return;
    SemanticsService.sendAnnouncement(view, message, TextDirection.ltr);
  }

  bool get screenReaderOn => _screenReaderOn();

  /// Sesli onay: ekran okuyucu açıksa ekran okuyucuyla, değilse TTS ile.
  void say(String text, {SpeechPriority priority = SpeechPriority.turn}) {
    if (text.trim().isEmpty) return;
    if (_screenReaderOn()) {
      _sendAnnouncement(text);
    } else {
      tts.speak(text, priority: priority, force: true);
    }
  }

  /// [say] gibi, ama okuma bitince tamamlanır (ör. mikrofon açılmadan
  /// önce). Ekran okuyucunun ne zaman bitirdiği bilinemediği için o
  /// durumda cümle uzunluğuna göre tahmini süre beklenir.
  Future<void> sayAndWait(String text) async {
    if (text.trim().isEmpty) return;
    if (_screenReaderOn()) {
      _sendAnnouncement(text);
      await Future<void>.delayed(estimatedSpeechDuration(text));
    } else {
      await tts.speakAndWait(text);
    }
  }

  /// Ekran açılınca okunacak amaç cümlesi. Ekran okuyucu açıksa onu zaten
  /// sayfa başlığından okur; bu yüzden yalnızca ekran okuyucu KAPALIYKEN
  /// TTS ile okunur (aynı cümle iki kez duyulmasın).
  void sayPagePurpose(String text) {
    if (_screenReaderOn() || text.trim().isEmpty) return;
    tts.speak(text, priority: SpeechPriority.turn, force: true);
  }

  /// [sayPagePurpose] gibi, ama okuma bitince tamamlanır. Ekran okuyucu
  /// açıksa başlığı onun okuması için tahmini süre beklenir.
  Future<void> sayPagePurposeAndWait(String text) async {
    if (text.trim().isEmpty) return;
    if (_screenReaderOn()) {
      await Future<void>.delayed(estimatedSpeechDuration(text));
    } else {
      await tts.speakAndWait(text);
    }
  }
}

/// Ekran okuyucunun bir cümleyi okuma süresi tahmini (normal hızda
/// saniyede ~14 harf, en az 1,5 sn).
@visibleForTesting
Duration estimatedSpeechDuration(String text) =>
    Duration(milliseconds: 1500 + text.length * 70);

final announcerProvider = Provider<Announcer>(
  (ref) => Announcer(ref.watch(ttsServiceProvider)),
);
