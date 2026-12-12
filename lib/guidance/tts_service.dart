import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Konuşma önceliği. Büyük olan önce okunur ve gerekirse küçük olanı keser.
enum SpeechPriority {
  info,
  turn,
  deviation,
  critical;

  bool operator >(SpeechPriority other) => index > other.index;
}

/// Asıl sesi çıkaran motor. Testlerde sahtesi kullanılır.
abstract class SpeechEngine {
  /// Türkçe sesi hazırlar. Türkçe ses yoksa false döner.
  Future<bool> init();

  /// Cümleyi okur; okuma bitince (ya da [stop] ile kesilince) tamamlanır.
  Future<void> speak(String text);

  Future<void> stop();

  /// Konuşma hızı (flutter_tts ölçeği: 0.0 - 1.0, normal 0.5).
  Future<void> setRate(double rate);
}

/// Ayarlardaki konuşma hızı seçenekleri.
enum SpeechRate {
  slow('Yavaş', 0.4),
  normal('Normal', 0.5),
  fast('Hızlı', 0.6);

  final String label;
  final double engineRate;

  const SpeechRate(this.label, this.engineRate);

  static SpeechRate fromName(String? name) =>
      values.where((r) => r.name == name).firstOrNull ?? normal;
}

/// flutter_tts ile gerçek ses.
class FlutterTtsEngine implements SpeechEngine {
  final FlutterTts _tts = FlutterTts();

  @override
  Future<bool> init() async {
    try {
      // speak() okuma bitince tamamlansın; kuyruk buna dayanıyor.
      await _tts.awaitSpeakCompletion(true);
      final available = await _tts.isLanguageAvailable('tr-TR');
      await _tts.setLanguage('tr-TR');
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        // Ekran kilitliyken de okunsun; müzik vb. varsa sesi kısılsın.
        await _tts.setSharedInstance(true);
        await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
          IosTextToSpeechAudioCategoryOptions.duckOthers,
          IosTextToSpeechAudioCategoryOptions.mixWithOthers,
        ], IosTextToSpeechAudioMode.voicePrompt);
      }
      return available == true;
    } catch (e) {
      debugPrint('TTS hazırlanamadı: $e');
      return false;
    }
  }

  @override
  Future<void> speak(String text) async {
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }

  @override
  Future<void> setRate(double rate) async {
    try {
      await _tts.setSpeechRate(rate);
    } catch (e) {
      debugPrint('Konuşma hızı ayarlanamadı: $e');
    }
  }
}

class _Utterance {
  final String text;
  final SpeechPriority priority;

  /// [TtsService.speakAndWait] için: okuma bitince ya da kesilince tamamlanır.
  final Completer<void>? done;

  _Utterance(this.text, this.priority, [this.done]);

  void finish() {
    final d = done;
    if (d != null && !d.isCompleted) d.complete();
  }
}

/// Sesli yönlendirme kuyruğu.
///
/// - Öncelik: kritik uyarı > sapma > dönüş > bilgi. Kuyrukta önceliği
///   yüksek olan önce okunur; o an okunandan daha öncelikli bir cümle
///   gelirse okunan kesilir.
/// - Aynı cümle [repeatWindow] (10 sn) içinde ikinci kez okunmaz.
/// - [repeatLast] son okunan cümleyi bu kurala takılmadan yeniden okur.
class TtsService {
  final SpeechEngine _engine;
  final DateTime Function() _now;
  final Duration repeatWindow;

  TtsService(
    this._engine, {
    DateTime Function()? now,
    this.repeatWindow = const Duration(seconds: 10),
  }) : _now = now ?? DateTime.now;

  final _queue = ListQueue<_Utterance>();
  final _lastSpokenAt = <String, DateTime>{};
  _Utterance? _current;
  String? _lastText;
  _Utterance? _lastInstruction;
  SpeechPriority _lastPriority = SpeechPriority.info;
  int _generation = 0;
  Future<bool>? _init;
  bool _disposed = false;

  /// Türkçe ses bulunamadıysa false (cihazda Türkçe ses paketi yok).
  /// Henüz denenmediyse null.
  bool? turkishVoiceAvailable;

  /// Son okunan (veya okunmakta olan) cümle.
  String? get lastSpoken => _lastText;

  bool get isSpeaking => _current != null;

  /// Kuyruktaki cümleler (okunan hariç), okunacakları sırayla.
  List<String> get pending => _queue.map((u) => u.text).toList();

  Future<bool> _ensureInit() => _init ??= _engine.init().then((ok) async {
    turkishVoiceAvailable = ok;
    if (_rate != SpeechRate.normal) await _engine.setRate(_rate.engineRate);
    return ok;
  });

  SpeechRate _rate = SpeechRate.normal;

  SpeechRate get rate => _rate;

  /// Konuşma hızını değiştirir (ayarlardan). Aynı değerde bir şey yapmaz.
  Future<void> setRate(SpeechRate rate) async {
    if (rate == _rate) return;
    _rate = rate;
    // Motor henüz hazırlanmadıysa hız, hazırlanırken uygulanır.
    if (_init != null) {
      await _init;
      await _engine.setRate(rate.engineRate);
    }
  }

  static String _key(String text) =>
      text.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  /// [text]'i kuyruğa ekler. Aynı cümle son 10 saniyede okunduysa ya da
  /// zaten kuyruktaysa eklenmez ve false döner. [force] bu kontrolü atlar
  /// (kullanıcının kendi istediği okumalar için).
  bool speak(
    String text, {
    SpeechPriority priority = SpeechPriority.info,
    bool force = false,
  }) => _enqueue(text, priority, force, null);

  /// [text]'i okur ve okuma bitince (ya da kesilince) tamamlanır. Ör. "Gitmek
  /// istediğiniz yeri söyleyin" bitmeden mikrofon açılmasın diye.
  Future<void> speakAndWait(
    String text, {
    SpeechPriority priority = SpeechPriority.turn,
  }) {
    final done = Completer<void>();
    if (!_enqueue(text, priority, true, done)) return Future.value();
    return done.future;
  }

  bool _enqueue(
    String text,
    SpeechPriority priority,
    bool force,
    Completer<void>? done,
  ) {
    if (_disposed || text.trim().isEmpty) return false;
    final key = _key(text);
    if (!force) {
      final last = _lastSpokenAt[key];
      if (last != null && _now().difference(last) < repeatWindow) return false;
      if (_current != null && _key(_current!.text) == key) return false;
      if (_queue.any((u) => _key(u.text) == key)) return false;
    }

    final utterance = _Utterance(text, priority, done);
    // Önceliğe göre sıralı ekle: aynı öncelikte gelen sıraya girer.
    final items = _queue.toList();
    final insertAt = items.indexWhere((u) => priority > u.priority);
    if (insertAt < 0) {
      items.add(utterance);
    } else {
      items.insert(insertAt, utterance);
    }
    _queue
      ..clear()
      ..addAll(items);

    final current = _current;
    if (current != null && priority > current.priority) {
      _interrupt();
    } else {
      _pump();
    }
    return true;
  }

  /// Son talimatı yeniden okur (tekrar önleme kuralı uygulanmaz).
  /// Bilgi cümleleri ("konum doğruluğu düzeldi" gibi) yerine en son
  /// okunan yönlendirme / uyarı tercih edilir; hiç yoksa son cümle okunur.
  bool repeatLast() {
    final instruction = _lastInstruction;
    if (instruction != null) {
      return speak(
        instruction.text,
        priority: instruction.priority,
        force: true,
      );
    }
    final text = _lastText;
    if (text == null) return false;
    return speak(text, priority: _lastPriority, force: true);
  }

  /// Okunanı keser ve kuyruğu boşaltır.
  Future<void> stopAll() async {
    for (final u in _queue) {
      u.finish();
    }
    _queue.clear();
    _generation++;
    _current?.finish();
    _current = null;
    try {
      await _engine.stop();
    } catch (_) {}
  }

  /// Okunmakta olanı keser; kuyruktaki en öncelikli cümleye geçer.
  void _interrupt() {
    _generation++;
    _current?.finish();
    _current = null;
    _engine.stop().catchError((_) {}).whenComplete(_pump);
  }

  Future<void> _pump() async {
    if (_disposed || _current != null || _queue.isEmpty) return;
    final utterance = _queue.removeFirst();
    final generation = ++_generation;
    _current = utterance;
    _lastText = utterance.text;
    _lastPriority = utterance.priority;
    if (utterance.priority != SpeechPriority.info) _lastInstruction = utterance;
    _lastSpokenAt[_key(utterance.text)] = _now();

    await _ensureInit();
    try {
      if (generation == _generation) await _engine.speak(utterance.text);
    } catch (e) {
      debugPrint('TTS okuyamadı: $e');
    }
    utterance.finish();
    // Bu arada kesildiyse sıradakini kesen taraf başlattı.
    if (generation != _generation) return;
    _current = null;
    _pump();
  }

  Future<void> dispose() async {
    await stopAll();
    _disposed = true;
  }
}
