import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Konuşma tanımanın sonucu.
sealed class ListenResult {
  const ListenResult();
}

/// Kullanıcının söylediği metin.
class Heard extends ListenResult {
  final String text;

  const Heard(this.text);
}

/// Kullanıcı konuşmadı ya da söylenen anlaşılamadı.
class NothingHeard extends ListenResult {
  const NothingHeard();
}

/// Mikrofon izni yok ya da cihazda konuşma tanıma yok.
class RecognizerUnavailable extends ListenResult {
  const RecognizerUnavailable();
}

/// Sesle hedef söyleme. Testlerde sahtesi kullanılır.
abstract class SpeechRecognizer {
  /// Bir kez dinler: kullanıcı susunca ya da [timeout] dolunca biter.
  Future<ListenResult> listenOnce({
    Duration timeout = const Duration(seconds: 8),
  });

  /// Dinlemeyi keser (ekrandan çıkılınca).
  Future<void> cancel();
}

/// speech_to_text ile cihazın Türkçe konuşma tanıması. İlk kullanımda
/// mikrofon izni istenir; izin verilmezse [RecognizerUnavailable] döner.
class DeviceSpeechRecognizer implements SpeechRecognizer {
  final SpeechToText _speech = SpeechToText();
  bool? _ready;
  Completer<ListenResult>? _pending;
  String _lastWords = '';

  Future<bool> _init() async {
    if (_ready == true) return true;
    try {
      _ready = await _speech.initialize(
        onStatus: (status) {
          if (status == SpeechToText.doneStatus ||
              status == SpeechToText.notListeningStatus) {
            _complete();
          }
        },
        onError: (error) => _complete(),
      );
    } catch (e) {
      debugPrint('Konuşma tanıma başlatılamadı: $e');
      _ready = false;
    }
    return _ready!;
  }

  void _complete() {
    final pending = _pending;
    if (pending == null || pending.isCompleted) return;
    _pending = null;
    final words = _lastWords.trim();
    pending.complete(words.isEmpty ? const NothingHeard() : Heard(words));
  }

  @override
  Future<ListenResult> listenOnce({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (!await _init()) return const RecognizerUnavailable();
    _lastWords = '';
    final completer = _pending = Completer<ListenResult>();
    try {
      await _speech.listen(
        onResult: (result) {
          _lastWords = result.recognizedWords;
          if (result.finalResult) _complete();
        },
        listenOptions: SpeechListenOptions(
          listenFor: timeout,
          pauseFor: const Duration(seconds: 3),
          localeId: 'tr_TR',
          partialResults: true,
          cancelOnError: true,
        ),
      );
    } catch (e) {
      debugPrint('Dinleme başlatılamadı: $e');
      _pending = null;
      return const RecognizerUnavailable();
    }
    // Eklenti "bitti" demezse diye güvenlik süresi.
    return completer.future.timeout(
      timeout + const Duration(seconds: 2),
      onTimeout: () {
        _speech.stop();
        final words = _lastWords.trim();
        return words.isEmpty ? const NothingHeard() : Heard(words);
      },
    );
  }

  @override
  Future<void> cancel() async {
    _pending = null;
    try {
      await _speech.cancel();
    } catch (_) {}
  }
}

final speechRecognizerProvider = Provider<SpeechRecognizer>(
  (ref) => DeviceSpeechRecognizer(),
);
