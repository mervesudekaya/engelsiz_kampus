import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_providers.dart';
import '../../backend/models/app_user.dart';
import '../../backend/models/help_request.dart';
import '../../backend/models/obstacle_report.dart';
import '../../core/data/campus_graph_provider.dart';
import '../../guidance/where_am_i.dart';
import '../../location/geo_utils.dart';

/// Basit tarih biçimi: "4.12.2026 14:05".
String formatDateTime(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.day}.${t.month}.${t.year} ${two(t.hour)}:${two(t.minute)}';
}

/// "4.12.2026".
String formatDate(DateTime t) => '${t.day}.${t.month}.${t.year}';

/// "6 dakikadır bekliyor" (yönetici listeleri).
String waitingFor(DateTime since, {DateTime? now}) {
  final minutes = (now ?? DateTime.now()).difference(since).inMinutes;
  if (minutes < 1) return 'Az önce geldi';
  if (minutes < 60) return '$minutes dakikadır bekliyor';
  final hours = minutes ~/ 60;
  if (hours < 24) return '$hours saattir bekliyor';
  return '${hours ~/ 24} gündür bekliyor';
}

/// Demo: yönetici paneli açılınca örnek veriler yüklensin mi? Testler
/// boş başlamak için false verir.
final demoAdminSamplesProvider = Provider<bool>((ref) => true);

/// Yönetici listelerinin baktığı süre: son 30 gün.
const adminWindow = Duration(days: 30);

final staffRequestsProvider = StreamProvider.autoDispose<List<HelpRequest>>(
  (ref) => ref
      .watch(helpServiceProvider)
      .watchForStaff(since: DateTime.now().subtract(adminWindow)),
);

final pendingReportsProvider = StreamProvider.autoDispose<List<ObstacleReport>>(
  (ref) => ref.watch(reportRepositoryProvider).watchPending(),
);

final reviewedReportsProvider =
    StreamProvider.autoDispose<List<ObstacleReport>>(
      (ref) => ref
          .watch(reportRepositoryProvider)
          .watchReviewed(
            since: DateTime.now().subtract(const Duration(days: 7)),
          ),
    );

final volunteersProvider = StreamProvider.autoDispose<List<VolunteerRecord>>(
  (ref) => ref.watch(volunteerDirectoryProvider).watchVolunteers(),
);

/// Talepleri yönetici listelerine ayırır.
class StaffRequestGroups {
  /// Birime düşen, hâlâ kimsenin kabul etmediği talepler (acil).
  final List<HelpRequest> unanswered;

  /// Gönüllülere soruluyor.
  final List<HelpRequest> waiting;
  final List<HelpRequest> accepted;

  /// Yeniden eskiye.
  final List<HelpRequest> completed;

  const StaffRequestGroups({
    required this.unanswered,
    required this.waiting,
    required this.accepted,
    required this.completed,
  });

  factory StaffRequestGroups.of(List<HelpRequest> all) => StaffRequestGroups(
    unanswered: [
      for (final r in all)
        if (r.status == HelpStatus.open && r.stage == HelpStage.staff) r,
    ],
    waiting: [
      for (final r in all)
        if (r.status == HelpStatus.open && r.stage != HelpStage.staff) r,
    ],
    accepted: [
      for (final r in all)
        if (r.status == HelpStatus.accepted) r,
    ],
    completed: [
      for (final r in all.reversed)
        if (r.status == HelpStatus.completed) r,
    ],
  );
}

/// Gönüllünün son 30 günde tamamladığı yardım sayısı.
int completedHelpCount(List<HelpRequest> all, String uid) => all
    .where((r) => r.status == HelpStatus.completed && r.acceptedBy == uid)
    .length;

/// Bildirimin yeri, personelin tanıyacağı biçimde: yol parçası, yoksa en
/// yakın kampüs noktası.
String reportPlace(WidgetRef ref, ObstacleReport report) {
  if (report.edgeLabel != null) return 'Yol: ${report.edgeLabel}';
  if (!report.hasLocation) return 'Konum yok.';
  final graph = ref.watch(campusGraphProvider).value;
  final near = graph == null
      ? null
      : nearestNode(graph, GeoPoint(report.latitude!, report.longitude!));
  return switch (near) {
    (final node, _) => 'Konum: ${node.name} yakını',
    null =>
      'Konum: ${report.latitude!.toStringAsFixed(5)}, '
          '${report.longitude!.toStringAsFixed(5)}',
  };
}

/// Kart üstündeki küçük "Demo örnek" etiketi.
class SampleBadge extends StatelessWidget {
  const SampleBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'Demo örnek',
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: scheme.onSecondaryContainer),
        ),
      ),
    );
  }
}

/// Liste boşken / yüklenirken / hata.
List<Widget> asyncSection<T>(
  AsyncValue<List<T>> value, {
  required String empty,
  required Widget Function(T item) item,
  required Widget Function(String text) status,
}) => switch (value) {
  AsyncData(:final value) when value.isEmpty => [status(empty)],
  AsyncData(:final value) => [for (final v in value) item(v)],
  AsyncError(:final error) => [status('Okunamadı: $error')],
  _ => [const LinearProgressIndicator()],
};
