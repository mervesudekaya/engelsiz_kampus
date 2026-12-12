import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_providers.dart';
import '../../backend/models/app_user.dart';
import '../../core/widgets/accessible_dialog.dart';
import '../../core/widgets/status_line.dart';
import 'admin_common.dart';
import 'admin_screen.dart' show DemoNotice;

/// Gönüllüler: mail doğrulama, müsaitlik, tamamlanan yardım sayısı;
/// personel gönüllüyü pasife alır / yeniden etkinleştirir.
class AdminVolunteersTab extends ConsumerStatefulWidget {
  final AppUser staff;
  final bool demo;

  const AdminVolunteersTab({
    super.key,
    required this.staff,
    required this.demo,
  });

  @override
  ConsumerState<AdminVolunteersTab> createState() => _AdminVolunteersTabState();
}

class _AdminVolunteersTabState extends ConsumerState<AdminVolunteersTab> {
  String? _message;

  Future<void> _setSuspended(VolunteerRecord v, bool suspend) async {
    if (suspend) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AccessibleDialog(
          title: '${v.label} pasife alınsın mı?',
          content: const [
            Text(
              'Pasif gönüllüye yardım talebi gitmez ve gönüllü paneline '
              'giremez. İstediğin zaman yeniden etkinleştirebilirsin.',
            ),
          ],
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Pasife al'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await ref
        .read(volunteerDirectoryProvider)
        .setSuspended(v.uid, suspend, adminUid: widget.staff.uid);
    if (mounted) {
      setState(
        () => _message = suspend
            ? '${v.label} pasife alındı.'
            : '${v.label} yeniden etkin.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final volunteers = ref.watch(volunteersProvider);
    final requests = ref.watch(staffRequestsProvider).value ?? const [];
    final list = volunteers.value;
    final active =
        list?.where((v) => !v.suspended && v.emailVerified).length ?? 0;
    final available =
        list
            ?.where((v) => !v.suspended && v.emailVerified && v.isAvailable)
            .length ??
        0;
    final passive = list?.where((v) => v.suspended).length ?? 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (widget.demo) const DemoNotice(),
        if (_message != null)
          Semantics(
            liveRegion: true,
            child: StatusLine(kind: StatusKind.info, text: _message!),
          ),
        const SectionHeader('Gönüllüler'),
        if (list != null)
          StatusLine(
            kind: StatusKind.info,
            icon: Icons.groups_outlined,
            text: 'Aktif: $active · Şu an müsait: $available · Pasif: $passive',
          ),
        ...asyncSection(
          volunteers,
          empty: 'Henüz gönüllü yok.',
          status: (t) => StatusLine(kind: StatusKind.info, text: t),
          item: (v) => _VolunteerCard(
            volunteer: v,
            completed: completedHelpCount(requests, v.uid),
            onToggle: () => _setSuspended(v, !v.suspended),
          ),
        ),
      ],
    );
  }
}

class _VolunteerCard extends StatelessWidget {
  final VolunteerRecord volunteer;
  final int completed;
  final VoidCallback onToggle;

  const _VolunteerCard({
    required this.volunteer,
    required this.completed,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final v = volunteer;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (v.isSample) const SampleBadge(),
            Text(
              v.label,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            if (v.email != null)
              Text(v.email!, style: theme.textTheme.bodyMedium),
            StatusLine(
              kind: v.emailVerified ? StatusKind.good : StatusKind.warning,
              icon: v.emailVerified
                  ? Icons.mark_email_read_outlined
                  : Icons.mark_email_unread_outlined,
              text: v.emailVerified
                  ? 'Mail doğrulandı.'
                  : 'Mail doğrulanmadı: gönüllü panele giremez.',
            ),
            StatusLine(
              kind: v.suspended
                  ? StatusKind.warning
                  : v.isAvailable
                  ? StatusKind.good
                  : StatusKind.info,
              icon: v.suspended
                  ? Icons.pause_circle_outline
                  : v.isAvailable
                  ? Icons.check_circle_outline
                  : Icons.circle_outlined,
              text: v.suspended
                  ? 'Pasif'
                        '${v.suspendedAt == null ? '' : ' (${formatDateTime(v.suspendedAt!)} tarihinden beri)'}'
                        '. Talep almaz.'
                  : v.isAvailable
                  ? 'Şu an müsait.'
                  : 'Şu an müsait değil.',
            ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.task_alt,
              text: 'Tamamlanan yardım (son 30 gün): $completed',
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onToggle,
              icon: Icon(v.suspended ? Icons.play_circle_outline : Icons.pause),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                foregroundColor: v.suspended ? null : theme.colorScheme.error,
              ),
              label: Text(
                v.suspended ? 'Yeniden etkinleştir' : 'Pasife al',
                semanticsLabel: v.suspended
                    ? '${v.label}: yeniden etkinleştir'
                    : '${v.label}: pasife al',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
