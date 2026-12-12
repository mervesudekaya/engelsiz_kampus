import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/support_config.dart';
import '../models/help_request.dart';

/// Sorumlu birime (Engelli Öğrenci Birimi) giden bildirimin özeti.
/// Kişinin adı ve kesin konumu YOKTUR; yalnızca yaklaşık bölge ve tür.
class StaffAlert {
  final String requestId;
  final HelpType type;
  final String areaLabel;
  final DateTime at;

  const StaffAlert({
    required this.requestId,
    required this.type,
    required this.areaLabel,
    required this.at,
  });
}

/// Kademeli desteğin son aşaması: gönüllülerden yanıt gelmezse sorumlu
/// birime haber verir.
abstract class StaffNotifier {
  /// Gerçek bir kanala bağlı değil (simülasyon).
  bool get isDemo;

  Future<void> notify(HelpRequest request);
}

/// Birimin gerçek iletişim bilgisi henüz yok ([SupportConfig]): bildirim
/// yalnızca kaydedilir, kimseye gitmez. Ekranda "Demo" diye belirtilir.
class SimulatedStaffNotifier implements StaffNotifier {
  final alerts = <StaffAlert>[];

  @override
  bool get isDemo => true;

  @override
  Future<void> notify(HelpRequest request) async {
    alerts.add(
      StaffAlert(
        requestId: request.id,
        type: request.type,
        areaLabel: request.areaLabel,
        at: DateTime.now(),
      ),
    );
    debugPrint(
      'Demo: ${SupportConfig.disabilityUnitName} bildirimi simüle edildi '
      '(${request.type.label}, ${request.areaLabel}).',
    );
  }
}

final staffNotifierProvider = Provider<StaffNotifier>(
  (ref) => SimulatedStaffNotifier(),
);
