import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/app_settings.dart';
import '../backend_providers.dart';
import '../models/obstacle_report.dart';

enum SubmitOutcome {
  /// Sunucuya (demo modunda yerel depoya) ulaştı.
  sent,

  /// Gönderilemedi; telefonda kuyrukta bekliyor.
  queued,
}

/// Gönderilmemiş engel bildirimlerinin kalıcı yerel kuyruğu.
///
/// Bildirim önce telefona yazılır, sonra gönderilmeye çalışılır; ancak
/// gönderim doğrulanınca kuyruktan silinir. Böylece internet yokken
/// bildirim kaybolmaz ve ekranda "gönderilmedi" diye açıkça görünür.
class ReportOutbox extends Notifier<List<ObstacleReport>> {
  static const storageKey = 'reportOutbox';

  /// Bu sürede onay gelmezse gönderilemedi sayılır (Firestore çevrimdışıyken
  /// yazma isteği hiç tamamlanmaz).
  static const sendTimeout = Duration(seconds: 10);

  bool _retrying = false;

  @override
  List<ObstacleReport> build() {
    final raw =
        ref.watch(sharedPreferencesProvider).getStringList(storageKey) ?? [];
    final items = <ObstacleReport>[];
    for (final entry in raw) {
      try {
        items.add(
          ObstacleReport.fromJson(jsonDecode(entry) as Map<String, Object?>),
        );
      } catch (e) {
        debugPrint('Bozuk kuyruk kaydı atlandı: $e');
      }
    }
    return items;
  }

  Future<void> _save(List<ObstacleReport> items) async {
    state = items;
    await ref.read(sharedPreferencesProvider).setStringList(storageKey, [
      for (final r in items) jsonEncode(r.toJson()),
    ]);
  }

  Future<SubmitOutcome> submit(ObstacleReport report) async {
    await _save([...state.where((r) => r.id != report.id), report]);
    return await _send(report, retry: false)
        ? SubmitOutcome.sent
        : SubmitOutcome.queued;
  }

  /// Kuyruktaki her bildirimi yeniden dener; gönderilen sayısını döner.
  Future<int> retryAll() async {
    if (_retrying) return 0;
    _retrying = true;
    var sent = 0;
    try {
      for (final report in [...state]) {
        if (await _send(report, retry: true)) sent++;
      }
    } finally {
      _retrying = false;
    }
    return sent;
  }

  Future<bool> _send(ObstacleReport report, {required bool retry}) async {
    try {
      var toSend = report;
      if (toSend.reporterUid.isEmpty) {
        // İlk açılışta internet yoksa anonim oturum da açılamamış olabilir.
        final user = await ref
            .read(authServiceProvider)
            .ensureSignedIn()
            .timeout(sendTimeout);
        if (user == null) return false;
        toSend = ObstacleReport.fromFirestore(report.id, {
          ...report.toFirestore(),
          'reporterUid': user.uid,
        });
      }
      await ref
          .read(reportRepositoryProvider)
          .submit(toSend, retry: retry)
          .timeout(sendTimeout);
      await _save(state.where((r) => r.id != report.id).toList());
      return true;
    } catch (e) {
      debugPrint('Bildirim kuyrukta kaldı: $e');
      return false;
    }
  }
}

final reportOutboxProvider =
    NotifierProvider<ReportOutbox, List<ObstacleReport>>(ReportOutbox.new);
