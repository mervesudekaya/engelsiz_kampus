import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/support_config.dart';
import '../../core/services/announcer.dart';
import '../../core/services/phone_dialer.dart';
import '../../core/widgets/simple_page.dart';

/// "Güvenliği Ara" metinleri (testler de kullanır).
abstract final class SafetyCallTexts {
  static const label = 'Güvenliği Ara';
  static const demoDetail = 'Demo: numara henüz tanımlı değil';
  static const demoSemantics =
      'Güvenliği Ara. Demo: güvenlik numarası henüz tanımlı değil, arama '
      'simüle edilir.';
  static const realSemantics =
      'Güvenliği Ara. Kampüs güvenliğini telefonla ara.';
  static const demoResult =
      'Demo: güvenlik araması simüle edildi. Gerçek numara henüz tanımlı '
      'değil. Acil bir durumdaysan 112\'yi ara.';
  static const dialFailed =
      'Arama ekranı açılamadı. Acil bir durumdaysan 112\'yi ara.';
}

/// Yardım ekranlarının altında her zaman duran büyük kırmızı düğme.
/// Numara [SupportConfig.securityPhone]'dan gelir; numara yoksa arama
/// simüle edilir ve bu ekranda ve sesli olarak "Demo" diye söylenir.
class SafetyCallButton extends ConsumerWidget {
  const SafetyCallButton({super.key});

  Future<void> _call(BuildContext context, WidgetRef ref) async {
    final announcer = ref.read(announcerProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    const number = SupportConfig.securityPhone;
    String? result;
    if (number == null) {
      result = SafetyCallTexts.demoResult;
    } else if (!await ref.read(phoneDialerProvider).dial(number)) {
      result = '${SafetyCallTexts.dialFailed} Güvenlik numarası: $number.';
    }
    if (result == null) return;
    announcer.say(result);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(result, style: const TextStyle(fontSize: 18)),
          duration: const Duration(seconds: 6),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const demo = SupportConfig.securityPhone == null;
    // Büyük yazıda düğme kısa kalsın (içerik için yer kalsın): açıklama
    // satırı yerine yalnızca "(Demo)".
    final large = isLargeText(context);
    return BigButton(
      label: demo && large
          ? '${SafetyCallTexts.label} (Demo)'
          : SafetyCallTexts.label,
      icon: Icons.local_police_outlined,
      tone: BigButtonTone.danger,
      detail: demo && !large ? SafetyCallTexts.demoDetail : null,
      semanticsLabel: demo
          ? SafetyCallTexts.demoSemantics
          : SafetyCallTexts.realSemantics,
      onPressed: () => _call(context, ref),
    );
  }
}
