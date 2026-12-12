import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// Gönüllülere yeni talep bildirimi (push) için cihaz kaydı.
///
/// Uygulama yalnızca gönüllü cihazının FCM kimliğini (Firebase Installation
/// ID) users/{uid}.pushId alanına yazar. Bildirimi GÖNDEREN taraf sunucudur
/// (Cloud Functions, README'de sonraki adım); istemci başka kişilere push
/// gönderemez.
abstract class PushService {
  /// Gönüllü "Müsaitim" dediğinde: izin ister ve cihazı kaydeder.
  /// İzin verilmezse false döner.
  Future<bool> registerVolunteer(String uid);

  /// "Müsait değilim": kaydı siler, bildirim gelmez.
  Future<void> unregisterVolunteer(String uid);
}

class FirebasePushService implements PushService {
  final FirebaseMessaging _messaging;
  final FirebaseFirestore _db;

  FirebasePushService(this._messaging, this._db);

  Future<void> _savePushId(String uid, String? pushId) => _db
      .collection('users')
      .doc(uid)
      .update({'pushId': pushId, 'updatedAt': DateTime.now()});

  @override
  Future<bool> registerVolunteer(String uid) async {
    try {
      final settings = await _messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return false;
      }
      final registered = _messaging.onRegistered.first.timeout(
        const Duration(seconds: 20),
      );
      await _messaging.register();
      await _savePushId(uid, await registered);
      return true;
    } catch (e) {
      debugPrint('Bildirim kaydı yapılamadı: $e');
      return false;
    }
  }

  @override
  Future<void> unregisterVolunteer(String uid) async {
    try {
      await _savePushId(uid, null);
      await _messaging.unregister();
    } catch (e) {
      debugPrint('Bildirim kaydı silinemedi: $e');
    }
  }
}

/// Demo modu: hiçbir şey gönderilmez, kimseye bildirim gitmez.
class NoopPushService implements PushService {
  @override
  Future<bool> registerVolunteer(String uid) async => true;

  @override
  Future<void> unregisterVolunteer(String uid) async {}
}
