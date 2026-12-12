import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Telefonun arama ekranını açar. Aramayı kullanıcı başlatır (tel:
/// bağlantısı; CALL_PHONE izni gerekmez).
abstract class PhoneDialer {
  /// Arama ekranı açıldıysa true.
  Future<bool> dial(String number);
}

class UrlLauncherPhoneDialer implements PhoneDialer {
  @override
  Future<bool> dial(String number) async {
    final uri = Uri(scheme: 'tel', path: number.replaceAll(' ', ''));
    try {
      return await launchUrl(uri);
    } catch (_) {
      return false;
    }
  }
}

final phoneDialerProvider = Provider<PhoneDialer>(
  (ref) => UrlLauncherPhoneDialer(),
);
