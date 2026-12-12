import 'dart:async';

import 'package:engelsiz_kampus/backend/auth/access_policy.dart';
import 'package:engelsiz_kampus/backend/auth/auth_service.dart';
import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/core/services/screen_awake.dart';
import 'package:engelsiz_kampus/core/services/speech_recognizer.dart';
import 'package:engelsiz_kampus/guidance/haptic_service.dart';
import 'package:engelsiz_kampus/guidance/tts_service.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';

/// Okunan cümleleri kaydeden sahte ses motoru.
///
/// [holdSpeech] true ise her okuma, [finishCurrent] çağrılana (ya da
/// [stop] ile kesilene) kadar sürer; kuyruk ve kesme davranışı böyle
/// denenir. false ise okuma hemen biter.
class FakeSpeechEngine implements SpeechEngine {
  final bool holdSpeech;
  final List<String> spoken = [];
  int stopCount = 0;
  Completer<void>? _current;

  FakeSpeechEngine({this.holdSpeech = false});

  @override
  Future<bool> init() async => true;

  @override
  Future<void> speak(String text) {
    spoken.add(text);
    if (!holdSpeech) return Future.value();
    final completer = Completer<void>();
    _current = completer;
    return completer.future;
  }

  void finishCurrent() {
    final c = _current;
    _current = null;
    if (c != null && !c.isCompleted) c.complete();
  }

  @override
  Future<void> stop() async {
    stopCount++;
    finishCurrent();
  }

  /// Son ayarlanan konuşma hızı (null: hiç ayarlanmadı, motorun normali).
  double? rate;

  @override
  Future<void> setRate(double rate) async => this.rate = rate;
}

class FakeVibrator implements Vibrator {
  final bool available;
  final List<List<int>> patterns = [];

  FakeVibrator({this.available = true});

  @override
  Future<bool> hasVibrator() async => available;

  @override
  Future<void> vibrate(List<int> pattern) async => patterns.add(pattern);
}

/// Titreşim çağrısında hata fırlatan (titreşimsiz cihaz / eklenti yok).
class ThrowingVibrator implements Vibrator {
  @override
  Future<bool> hasVibrator() => throw UnsupportedError('titreşim yok');

  @override
  Future<void> vibrate(List<int> pattern) =>
      throw UnsupportedError('titreşim yok');
}

LocationFix fixAt(
  GeoPoint point, {
  double? accuracy = 5,
  double? heading,
  DateTime? time,
}) => LocationFix(
  point: point,
  accuracyMeters: accuracy,
  heading: heading,
  timestamp: time ?? DateTime(2026),
);

/// Sahte konuşma tanıma: sırayla [results] döner; bitince "izin yok".
class FakeSpeechRecognizer implements SpeechRecognizer {
  final List<ListenResult> results;
  int listenCount = 0;
  int cancelCount = 0;

  /// true ise dinleme [cancel] çağrılana kadar sürer.
  final bool hold;
  Completer<ListenResult>? _held;

  FakeSpeechRecognizer([List<ListenResult>? results])
    : results = results ?? [const RecognizerUnavailable()],
      hold = false;

  FakeSpeechRecognizer.holding() : results = [], hold = true;

  @override
  Future<ListenResult> listenOnce({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    listenCount++;
    if (hold) return (_held = Completer<ListenResult>()).future;
    return results.isEmpty
        ? const RecognizerUnavailable()
        : results.removeAt(0);
  }

  @override
  Future<void> cancel() async {
    cancelCount++;
    final held = _held;
    if (held != null && !held.isCompleted) {
      held.complete(const NothingHeard());
    }
  }
}

/// Ekranın açık tutulup tutulmadığını kaydeder.
class FakeScreenAwake implements ScreenAwake {
  final List<bool> calls = [];

  bool get isOn => calls.isNotEmpty && calls.last;

  @override
  Future<void> keepOn(bool on) async => calls.add(on);
}

/// Belirli bir kullanıcıyla (rol, mail, doğrulama) açılan oturum: yetki
/// kontrollerini Firebase olmadan denemek için.
class FixedUserAuthService implements AuthService {
  AppUser? user;

  FixedUserAuthService(this.user);

  @override
  AppUser? get currentUser => user;

  @override
  Stream<AppUser?> watchUser() => Stream.value(user);

  @override
  Future<AppUser?> ensureSignedIn() async => user;

  @override
  Future<void> signInWithEmail(
    String email,
    String password, {
    AccountKind kind = AccountKind.any,
  }) async => checkCredentials(email, password, kind: kind);

  @override
  Future<void> registerStudent(String email, String password) async =>
      checkCredentials(
        email,
        password,
        kind: AccountKind.student,
        registering: true,
      );

  int verificationMails = 0;

  @override
  Future<void> sendEmailVerification() async => verificationMails++;

  @override
  Future<AppUser?> reloadUser() async => user;

  @override
  Future<void> signOut() async => user = null;

  @override
  Future<void> setAvailable(
    bool value, {
    double? latitude,
    double? longitude,
  }) async {}

  @override
  Future<List<VolunteerPresence>> availableVolunteers() async => const [];

  @override
  Stream<VolunteerAvailability> watchAvailableVolunteers() =>
      Stream.value(const VolunteerAvailability(count: 0));
}
