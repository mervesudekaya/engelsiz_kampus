import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/models/app_user.dart';
import '../../backend/models/obstacle_report.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/accessible_dialog.dart';
import '../../core/widgets/status_line.dart';

/// Basit tarih biçimi: "4.12.2026 14:05".
String formatDateTime(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.day}.${t.month}.${t.year} ${two(t.hour)}:${two(t.minute)}';
}

/// Yönetici: bekleyen bildirimleri onaylar / reddeder; onaylı engelleri
/// kaldırır.
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    final demo = ref.watch(backendModeProvider).isDemo;
    final design = AppDesign.of(context);
    return Scaffold(
      // Yönetici tarafının vurgusu: koyu lacivert üst çubuk.
      appBar: AppBar(
        title: const Text('Yönetici paneli'),
        backgroundColor: design.staffAccent,
        foregroundColor: design.onStaffAccent,
        titleTextStyle: Theme.of(context).appBarTheme.titleTextStyle
            ?.copyWith(color: design.onStaffAccent),
      ),
      body: SafeArea(
        top: false,
        child: user == null || !user.role.isAdmin
            ? _NotAllowed(user: user)
            : _AdminBody(adminUid: user.uid, demo: demo),
      ),
    );
  }
}

class _NotAllowed extends StatelessWidget {
  final AppUser? user;

  const _NotAllowed({required this.user});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const StatusLine(
          kind: StatusKind.warning,
          icon: Icons.lock_outline,
          text:
              'Bu ekran yalnızca yöneticiler içindir. Yönetici hesabıyla '
              'giriş yapın.',
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => context.push(AppRoutes.signIn),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          child: const Text('Giriş ekranına git'),
        ),
      ],
    );
  }
}

class _AdminBody extends ConsumerWidget {
  final String adminUid;
  final bool demo;

  const _AdminBody({required this.adminUid, required this.demo});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(reportRepositoryProvider);
    final pending = ref.watch(_pendingReportsProvider);
    final obstacles = ref.watch(activeObstaclesProvider);
    final now = DateTime.now();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (demo)
          const StatusLine(
            kind: StatusKind.info,
            icon: Icons.science_outlined,
            text:
                'Demo modu: yalnızca bu telefondaki demo bildirimleri '
                'görünür.',
          ),
        const SectionHeader('Bekleyen bildirimler'),
        ...switch (pending) {
          AsyncData(:final value) when value.isEmpty => [
            const StatusLine(
              kind: StatusKind.good,
              text: 'Bekleyen bildirim yok.',
            ),
          ],
          AsyncData(:final value) => [
            for (final report in value)
              _PendingReportCard(report: report, adminUid: adminUid),
          ],
          AsyncError(:final error) => [
            StatusLine(
              kind: StatusKind.warning,
              text: 'Bildirimler okunamadı: $error',
            ),
          ],
          _ => [const LinearProgressIndicator()],
        },
        const SectionHeader('Onaylı engeller'),
        ...switch (obstacles) {
          AsyncData(:final value) when value.isEmpty => [
            const StatusLine(kind: StatusKind.info, text: 'Kapalı yol yok.'),
          ],
          AsyncData(:final value) => [
            for (final o in value)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${o.category.label}: ${o.edgeLabel ?? o.edgeId}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      StatusLine(
                        kind: o.isActiveAt(now)
                            ? StatusKind.warning
                            : StatusKind.info,
                        text: o.isActiveAt(now)
                            ? 'Yol kapalı sayılıyor. Bitiş: '
                                  '${formatDateTime(o.expiresAt)}'
                            : 'Süresi doldu, pasif '
                                  '(${formatDateTime(o.expiresAt)}).',
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () => repo.deactivateObstacle(o.id),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: Text(
                          'Engeli kaldır',
                          semanticsLabel:
                              '${o.edgeLabel ?? o.edgeId} engelini kaldır',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
          AsyncError(:final error) => [
            StatusLine(
              kind: StatusKind.warning,
              text: 'Engeller okunamadı: $error',
            ),
          ],
          _ => [const LinearProgressIndicator()],
        },
      ],
    );
  }
}

final _pendingReportsProvider =
    StreamProvider.autoDispose<List<ObstacleReport>>(
      (ref) => ref.watch(reportRepositoryProvider).watchPending(),
    );

class _PendingReportCard extends ConsumerWidget {
  final ObstacleReport report;
  final String adminUid;

  const _PendingReportCard({required this.report, required this.adminUid});

  Future<void> _approve(BuildContext context, WidgetRef ref) async {
    final decision = await showDialog<(int, bool)>(
      context: context,
      builder: (context) => _ApproveDialog(report: report),
    );
    if (decision == null) return;
    final (days, closes) = decision;
    await ref
        .read(reportRepositoryProvider)
        .approve(
          report,
          adminUid: adminUid,
          duration: Duration(days: days),
          closesEdge: closes,
        );
  }

  Future<void> _reject(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AccessibleDialog(
        title: 'Bildirim reddedilsin mi?',
        content: [
          Text(
            '${report.category.label} bildirimi reddedilecek ve '
            'rotaları etkilemeyecek.',
          ),
        ],
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reddet'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(reportRepositoryProvider)
          .reject(report, adminUid: adminUid);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final accuracy = report.accuracyMeters;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(report.category.label, style: theme.textTheme.titleLarge),
            Text(
              formatDateTime(report.createdAt),
              style: theme.textTheme.bodyMedium,
            ),
            if (report.description != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '“${report.description}”',
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.alt_route,
              text: report.edgeLabel == null
                  ? 'Yol parçası belirlenemedi.'
                  : 'Yol: ${report.edgeLabel}',
            ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.my_location,
              text: !report.hasLocation
                  ? 'Konum yok.'
                  : 'Konum: ${report.latitude!.toStringAsFixed(5)}, '
                        '${report.longitude!.toStringAsFixed(5)}'
                        '${accuracy == null ? '' : ' (±${accuracy.round()} m)'}',
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () => _approve(context, ref),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: Text(
                      'Onayla',
                      semanticsLabel:
                          '${report.category.label} bildirimini onayla',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _reject(context, ref),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: Text(
                      'Reddet',
                      semanticsLabel:
                          '${report.category.label} bildirimini reddet',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Onay: süre ve "yolu tamamen kapatıyor mu?" seçimi. (gün, kapatır) döner.
class _ApproveDialog extends StatefulWidget {
  final ObstacleReport report;

  const _ApproveDialog({required this.report});

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  static const durations = {1: '1 gün', 3: '3 gün', 7: '7 gün', 30: '30 gün'};
  int _days = 3;
  late bool _closes =
      widget.report.category.closesEdgeByDefault &&
      widget.report.edgeId != null;

  @override
  Widget build(BuildContext context) {
    final hasEdge = widget.report.edgeId != null;
    return AccessibleDialog(
      title: 'Bildirimi onayla',
      content: [
        const Text('Engel ne kadar sürecek?'),
        RadioGroup<int>(
          groupValue: _days,
          onChanged: (v) => setState(() => _days = v ?? _days),
          child: Column(
            children: [
              for (final MapEntry(key: days, value: label) in durations.entries)
                RadioListTile<int>(value: days, title: Text(label)),
            ],
          ),
        ),
        SwitchListTile(
          value: _closes,
          onChanged: hasEdge ? (v) => setState(() => _closes = v) : null,
          title: const Text('Yolu tamamen kapatıyor'),
          subtitle: Text(
            hasEdge
                ? 'Açıksa bu yol süre boyunca rotalarda kullanılmaz.'
                : 'Bildirimde yol parçası yok; rota etkilenmez.',
          ),
        ),
      ],
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((_days, _closes)),
          child: const Text('Onayla'),
        ),
      ],
    );
  }
}
