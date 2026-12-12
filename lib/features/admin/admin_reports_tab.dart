import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/admin/demo_samples.dart';
import '../../backend/backend_providers.dart';
import '../../backend/models/app_user.dart';
import '../../backend/models/obstacle_report.dart';
import '../../core/widgets/accessible_dialog.dart';
import '../../core/widgets/status_line.dart';
import 'admin_common.dart';
import 'admin_screen.dart' show DemoNotice;

/// Personelin adı: kararlarda "kimin onayladığı" olarak kaydedilir.
String staffName(AppUser staff) =>
    staff.displayName ?? staff.email ?? staff.uid;

/// Engel bildirimleri: bekleyenler (onay / ret, kısa açıklama, bitiş
/// tarihi), son kararlar (kim, ne zaman, açıklama), kapalı güzergâhlar.
class AdminReportsTab extends ConsumerStatefulWidget {
  final AppUser staff;
  final bool demo;

  const AdminReportsTab({super.key, required this.staff, required this.demo});

  @override
  ConsumerState<AdminReportsTab> createState() => _AdminReportsTabState();
}

class _AdminReportsTabState extends ConsumerState<AdminReportsTab> {
  String? _message;

  void _say(String text) {
    if (mounted) setState(() => _message = text);
  }

  Future<void> _approve(ObstacleReport report) async {
    final decision = await showDialog<ApproveDecision>(
      context: context,
      builder: (context) => ApproveReportDialog(report: report),
    );
    if (decision == null) return;
    await ref
        .read(reportRepositoryProvider)
        .approve(
          report,
          adminUid: widget.staff.uid,
          reviewerName: staffName(widget.staff),
          duration: decision.duration,
          closesEdge: decision.closesEdge,
          note: decision.note,
        );
    _say(
      '${report.category.label} bildirimi onaylandı. Bitiş: '
      '${formatDateTime(decision.until)}.',
    );
  }

  Future<void> _reject(ObstacleReport report) async {
    final note = await showDialog<String>(
      context: context,
      builder: (context) => _RejectDialog(report: report),
    );
    if (note == null) return;
    await ref
        .read(reportRepositoryProvider)
        .reject(
          report,
          adminUid: widget.staff.uid,
          reviewerName: staffName(widget.staff),
          note: note,
        );
    _say('${report.category.label} bildirimi reddedildi.');
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(reportRepositoryProvider);
    final now = DateTime.now();
    Widget status(String text, {StatusKind kind = StatusKind.good}) =>
        StatusLine(kind: kind, text: text);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (widget.demo) const DemoNotice(),
        if (_message != null)
          Semantics(
            liveRegion: true,
            child: StatusLine(kind: StatusKind.info, text: _message!),
          ),
        const SectionHeader('Bekleyen bildirimler'),
        ...asyncSection(
          ref.watch(pendingReportsProvider),
          empty: 'Bekleyen bildirim yok.',
          status: status,
          item: (r) => _PendingReportCard(
            report: r,
            onApprove: () => _approve(r),
            onReject: () => _reject(r),
          ),
        ),
        const SectionHeader('Kapalı güzergâhlar'),
        ...asyncSection(
          ref.watch(activeObstaclesProvider),
          empty: 'Kapalı yol yok.',
          status: (t) => status(t, kind: StatusKind.info),
          item: (o) => Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isDemoSample(o.id)) const SampleBadge(),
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
        ),
        const SectionHeader('Son kararlar (7 gün)'),
        ...asyncSection(
          ref.watch(reviewedReportsProvider),
          empty: 'Son 7 günde karar verilen bildirim yok.',
          status: (t) => status(t, kind: StatusKind.info),
          item: (r) => _ReviewedReportCard(report: r),
        ),
      ],
    );
  }
}

class _PendingReportCard extends ConsumerWidget {
  final ObstacleReport report;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const _PendingReportCard({
    required this.report,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isDemoSample(report.id)) const SampleBadge(),
            Text(
              report.category.label,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.event_outlined,
              text: 'Tarih: ${formatDateTime(report.createdAt)}',
            ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.place_outlined,
              text: reportPlace(ref, report),
            ),
            if (report.description != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '“${report.description}”',
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: onApprove,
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
                    onPressed: onReject,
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

class _ReviewedReportCard extends StatelessWidget {
  final ObstacleReport report;

  const _ReviewedReportCard({required this.report});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final approved = report.status == ReportStatus.approved;
    final who = report.reviewerName ?? report.reviewedBy ?? 'bilinmiyor';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isDemoSample(report.id)) const SampleBadge(),
            Text(
              '${approved ? 'Onaylandı' : 'Reddedildi'}: '
              '${report.category.label}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            StatusLine(
              kind: approved ? StatusKind.good : StatusKind.info,
              icon: Icons.person_outline,
              text:
                  'Karar veren: $who'
                  '${report.reviewedAt == null ? '' : ' (${formatDateTime(report.reviewedAt!)})'}',
            ),
            if (report.reviewNote != null)
              StatusLine(
                kind: StatusKind.info,
                icon: Icons.notes,
                text: 'Açıklama: ${report.reviewNote}',
              ),
            if (approved && report.expiresAt != null)
              StatusLine(
                kind: StatusKind.info,
                icon: Icons.event_available_outlined,
                text:
                    'Bitiş: ${formatDateTime(report.expiresAt!)}'
                    '${report.closesEdge == true ? ' · yol kapatıldı' : ''}',
              ),
          ],
        ),
      ),
    );
  }
}

/// Onay kararı: bitiş zamanı, yol kapanıyor mu, kısa açıklama.
class ApproveDecision {
  final DateTime until;

  /// Hazır süre seçildiyse tam gün sayısı; takvimden seçildiyse null.
  final int? days;
  final bool closesEdge;
  final String? note;

  const ApproveDecision({
    required this.until,
    required this.closesEdge,
    this.days,
    this.note,
  });

  /// Engelin süresi (hazır sürede tam gün).
  Duration get duration =>
      days != null ? Duration(days: days!) : until.difference(DateTime.now());
}

/// Onay: geçici engelin bitiş tarihi (hazır süreler ya da takvimden),
/// "yolu tamamen kapatıyor mu?" ve isteğe bağlı kısa açıklama.
class ApproveReportDialog extends StatefulWidget {
  final ObstacleReport report;

  /// Testler için "şimdi".
  final DateTime Function() now;

  const ApproveReportDialog({
    super.key,
    required this.report,
    this.now = DateTime.now,
  });

  @override
  State<ApproveReportDialog> createState() => _ApproveReportDialogState();
}

class _ApproveReportDialogState extends State<ApproveReportDialog> {
  static const durations = {1: '1 gün', 3: '3 gün', 7: '7 gün', 30: '30 gün'};

  /// Hazır süre (gün) ya da takvimden seçilince null.
  int? _days = 3;
  DateTime? _pickedDate;
  late bool _closes =
      widget.report.category.closesEdgeByDefault &&
      widget.report.edgeId != null;
  final _note = TextEditingController();

  DateTime get _until {
    final picked = _pickedDate;
    if (_days == null && picked != null) {
      // Seçilen günün sonuna kadar.
      return DateTime(picked.year, picked.month, picked.day, 23, 59);
    }
    return widget.now().add(Duration(days: _days ?? 3));
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = widget.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDate: _pickedDate ?? today.add(const Duration(days: 1)),
      helpText: 'Engelin bitiş tarihi',
      cancelText: 'Vazgeç',
      confirmText: 'Seç',
    );
    if (picked != null) {
      setState(() {
        _pickedDate = picked;
        _days = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasEdge = widget.report.edgeId != null;
    return AccessibleDialog(
      title: 'Bildirimi onayla',
      content: [
        const Text('Geçici engel ne zamana kadar sürecek?'),
        RadioGroup<int?>(
          groupValue: _days,
          onChanged: (v) => setState(() => _days = v),
          child: Column(
            children: [
              for (final MapEntry(key: days, value: label) in durations.entries)
                RadioListTile<int?>(value: days, title: Text(label)),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Icons.calendar_month_outlined),
          style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52)),
          label: Text(
            _days == null && _pickedDate != null
                ? 'Seçilen tarih: ${formatDate(_pickedDate!)}'
                : 'Takvimden bitiş tarihi seç',
          ),
        ),
        Semantics(
          liveRegion: true,
          child: Text(
            'Bitiş: ${formatDateTime(_until)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        SwitchListTile(
          value: _closes,
          onChanged: hasEdge ? (v) => setState(() => _closes = v) : null,
          title: const Text('Yolu tamamen kapatıyor'),
          subtitle: Text(
            hasEdge
                ? 'Açıksa bu yol bitişe kadar rotalarda kullanılmaz.'
                : 'Bildirimde yol parçası yok; rota etkilenmez.',
          ),
        ),
        TextField(
          controller: _note,
          maxLength: 300,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Kısa açıklama (isteğe bağlı)',
            hintText: 'Örn. Kazı bir hafta sürecek.',
          ),
        ),
      ],
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            ApproveDecision(
              until: _until,
              days: _days,
              closesEdge: _closes,
              note: _note.text,
            ),
          ),
          child: const Text('Onayla'),
        ),
      ],
    );
  }
}

/// Ret: isteğe bağlı kısa açıklama. Açıklamayı (boş olabilir) döner;
/// Vazgeç'te null.
class _RejectDialog extends StatefulWidget {
  final ObstacleReport report;

  const _RejectDialog({required this.report});

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AccessibleDialog(
    title: 'Bildirim reddedilsin mi?',
    content: [
      Text(
        '${widget.report.category.label} bildirimi reddedilecek ve '
        'rotaları etkilemeyecek.',
      ),
      TextField(
        controller: _note,
        maxLength: 300,
        maxLines: 2,
        decoration: const InputDecoration(
          labelText: 'Kısa açıklama (isteğe bağlı)',
          hintText: 'Örn. Yerinde kontrol edildi, engel yok.',
        ),
      ),
    ],
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Vazgeç'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_note.text),
        child: const Text('Reddet'),
      ),
    ],
  );
}
