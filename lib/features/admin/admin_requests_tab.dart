import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/admin/demo_samples.dart';
import '../../backend/backend_providers.dart';
import '../../backend/help/help_service.dart';
import '../../backend/models/app_user.dart';
import '../../backend/models/help_request.dart';
import '../../core/widgets/status_line.dart';
import 'admin_common.dart';
import 'admin_screen.dart' show DemoNotice;

/// Yardım talepleri: birime düşen (cevapsız), bekleyen, kabul edilen,
/// tamamlanan. Birime düşen talebi personel "İlgileniyorum" ile üstlenir.
class AdminRequestsTab extends ConsumerStatefulWidget {
  final AppUser staff;
  final bool demo;

  const AdminRequestsTab({super.key, required this.staff, required this.demo});

  @override
  ConsumerState<AdminRequestsTab> createState() => _AdminRequestsTabState();
}

class _AdminRequestsTabState extends ConsumerState<AdminRequestsTab> {
  String? _message;

  Future<void> _claim(HelpRequest r) async {
    final outcome = await ref
        .read(helpServiceProvider)
        .claimForStaff(r.id, widget.staff.uid);
    if (!mounted) return;
    setState(
      () => _message = switch (outcome) {
        AcceptOutcome.accepted =>
          'Talebi üstlendin. Öğrenciye "Engelli Öğrenci Birimi kabul '
              'etti" denildi. Talep "Kabul edilen" listesinde.',
        AcceptOutcome.alreadyTaken =>
          'Bu talep az önce başka biri tarafından kabul edildi ya da kapandı.',
        AcceptOutcome.notOffered =>
          'Bu talep henüz birime düşmedi; gönüllülere soruluyor.',
        AcceptOutcome.notFound => 'Talep bulunamadı.',
      },
    );
  }

  Future<void> _complete(HelpRequest r) async {
    await ref.read(helpServiceProvider).finish(r.id, HelpStatus.completed);
    if (mounted) {
      setState(() => _message = 'Yardım tamamlandı olarak kaydedildi.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(staffRequestsProvider);
    final requests = value.value;
    final groups = requests == null ? null : StaffRequestGroups.of(requests);

    Widget card(HelpRequest r, _Kind kind) => _RequestCard(
      request: r,
      kind: kind,
      staffUid: widget.staff.uid,
      onClaim: () => _claim(r),
      onComplete: () => _complete(r),
    );

    List<Widget> section(
      String title,
      List<HelpRequest>? items,
      _Kind kind,
      String empty,
    ) => [
      SectionHeader(title),
      if (items == null)
        value.hasError
            ? StatusLine(
                kind: StatusKind.warning,
                text: 'Talepler okunamadı: ${value.error}',
              )
            : const LinearProgressIndicator()
      else if (items.isEmpty)
        StatusLine(kind: StatusKind.good, text: empty)
      else
        for (final r in items) card(r, kind),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (widget.demo) const DemoNotice(),
        if (_message != null)
          Semantics(
            liveRegion: true,
            child: StatusLine(kind: StatusKind.info, text: _message!),
          ),
        ...section(
          'Birime düşen (cevapsız)',
          groups?.unanswered,
          _Kind.unanswered,
          'Birime düşen talep yok.',
        ),
        ...section(
          'Bekleyen',
          groups?.waiting,
          _Kind.waiting,
          'Gönüllülere sorulan talep yok.',
        ),
        ...section(
          'Kabul edilen',
          groups?.accepted,
          _Kind.accepted,
          'Şu an süren yardım yok.',
        ),
        ...section(
          'Tamamlanan (son 30 gün)',
          groups?.completed.take(20).toList(),
          _Kind.completed,
          'Tamamlanan yardım yok.',
        ),
      ],
    );
  }
}

enum _Kind { unanswered, waiting, accepted, completed }

class _RequestCard extends StatelessWidget {
  final HelpRequest request;
  final _Kind kind;
  final String staffUid;
  final VoidCallback onClaim;
  final VoidCallback onComplete;

  const _RequestCard({
    required this.request,
    required this.kind,
    required this.staffUid,
    required this.onClaim,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final r = request;
    final urgent = kind == _Kind.unanswered;
    final mine = r.acceptedBy == staffUid;
    final who = r.claimedByStaff
        ? mine
              ? 'Sen ilgileniyorsun (Engelli Öğrenci Birimi).'
              : 'Engelli Öğrenci Birimi ilgileniyor.'
        : 'Kabul eden gönüllü: ${r.volunteerName ?? 'bir gönüllü'}.';
    return Card(
      color: urgent ? scheme.errorContainer : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: urgent
            ? BorderSide(color: scheme.error, width: 2)
            : BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isDemoSample(r.id)) const SampleBadge(),
            Text(
              r.type.label,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: urgent ? scheme.onErrorContainer : null,
              ),
            ),
            StatusLine(
              kind: urgent ? StatusKind.warning : StatusKind.info,
              icon: Icons.schedule,
              text: switch (kind) {
                _Kind.completed =>
                  'Tamamlandı: ${formatDateTime(r.closedAt ?? r.createdAt)}',
                _Kind.accepted =>
                  'Açıldı: ${formatDateTime(r.createdAt)}. Kabul: '
                      '${formatDateTime(r.acceptedAt ?? r.createdAt)}.',
                _ => waitingFor(r.createdAt),
              },
            ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.place_outlined,
              text: 'Yaklaşık konum: ${r.areaLabel}',
            ),
            if (kind == _Kind.accepted || kind == _Kind.completed)
              StatusLine(
                kind: StatusKind.good,
                icon: Icons.how_to_reg,
                text: who,
              ),
            if (kind == _Kind.waiting)
              StatusLine(
                kind: StatusKind.info,
                icon: Icons.near_me_outlined,
                text: r.stage == HelpStage.nearby
                    ? 'En yakın gönüllülere soruluyor.'
                    : 'Tüm müsait gönüllülere soruluyor.',
              ),
            if (r.note != null)
              Text('“${r.note}”', style: theme.textTheme.bodyLarge),
            if (urgent) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onClaim,
                icon: const Icon(Icons.front_hand_outlined),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(60),
                  textStyle: theme.textTheme.titleLarge,
                ),
                label: Text(
                  'İlgileniyorum',
                  semanticsLabel:
                      '${r.type.label}, ${r.areaLabel}: ilgileniyorum, '
                      'talebi üstlen',
                ),
              ),
            ],
            if (kind == _Kind.accepted && mine) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onComplete,
                icon: const Icon(Icons.check),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                label: const Text('Yardım tamamlandı'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
