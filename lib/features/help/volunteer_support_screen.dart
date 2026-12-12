import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/auth/auth_service.dart';
import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/help/help_escalation.dart';
import '../../backend/help/help_session.dart';
import '../../backend/models/app_user.dart';
import '../../backend/models/help_request.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/accessible_dialog.dart';
import '../../core/widgets/hero_card.dart';
import '../../core/widgets/status_line.dart';
import '../../core/widgets/tab_widgets.dart';
import '../settings/settings_screen.dart';

/// Kart açıklaması: müsait gönüllü varken.
const helpCardDescription =
    'Doğrulanmış kampüs gönüllülerinden güvenli destek al';

/// Kart açıklaması: müsait gönüllü yokken. "Yardım yolda" gibi yanlış bir
/// şey söylenmez.
const helpCardNoVolunteer =
    'Şu an müsait gönüllü yok. Talebin bir gönüllü müsait olunca '
    'iletilecek.';

/// Yardım sekmesi: müsait gönüllü sayısı, büyük "Gönüllüden Yardım İste"
/// kartı (ya da sürmekte olan talebin takibi) ve gizlilik notu.
class VolunteerSupportScreen extends ConsumerWidget {
  const VolunteerSupportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(helpSessionProvider);
    final availability = ref.watch(availableVolunteersProvider);
    final demo = ref.watch(backendModeProvider).isDemo;
    final noVolunteer = switch (availability) {
      AsyncData(:final value) => !value.offline && value.count == 0,
      _ => false,
    };

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.s2,
            AppSpace.s2,
            AppSpace.s2,
            AppSpace.s3,
          ),
          children: [
            // Wrap: büyük yazıda rozet başlığın altına iner.
            Wrap(
              spacing: AppSpace.s1,
              runSpacing: AppSpace.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const TabPageTitle('Gönüllü Desteği'),
                VolunteerBadge(availability: availability),
                if (demo)
                  const StatusBadge(
                    icon: Icons.science_outlined,
                    text: 'Demo',
                    semanticsLabel: 'Demo modu',
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.s3),
            if (session.request != null)
              _RequestTrackingCard(session: session, demo: demo)
            else
              _AskHelpCard(noVolunteer: noVolunteer),
            const SizedBox(height: AppSpace.s2),
            const _PrivacyNote(),
          ],
        ),
      ),
    );
  }
}

/// Müsait gönüllü rozeti: "3 Müsait", "Müsait gönüllü yok", "Çevrimdışı".
/// Sayı gerçek veriden (müsaitlik kayıtları) gelir.
class VolunteerBadge extends StatelessWidget {
  final AsyncValue<VolunteerAvailability> availability;

  const VolunteerBadge({super.key, required this.availability});

  @override
  Widget build(BuildContext context) {
    return switch (availability) {
      AsyncData(:final value) when value.offline => const StatusBadge(
        icon: Icons.cloud_off,
        text: 'Çevrimdışı',
        semanticsLabel: 'Çevrimdışı: müsait gönüllü sayısı alınamıyor',
        liveRegion: true,
      ),
      AsyncData(:final value) when value.count > 0 => StatusBadge(
        icon: Icons.check_circle,
        text: '${value.count} Müsait',
        tone: BadgeTone.good,
        semanticsLabel: '${value.count} gönüllü müsait',
        liveRegion: true,
      ),
      AsyncData() => const StatusBadge(
        icon: Icons.person_off_outlined,
        text: 'Müsait gönüllü yok',
        liveRegion: true,
      ),
      AsyncError() => const StatusBadge(
        icon: Icons.cloud_off,
        text: 'Çevrimdışı',
        semanticsLabel: 'Çevrimdışı: müsait gönüllü sayısı alınamıyor',
        liveRegion: true,
      ),
      _ => const StatusBadge(
        icon: Icons.hourglass_empty,
        text: 'Denetleniyor',
        semanticsLabel: 'Müsait gönüllü sayısı denetleniyor',
      ),
    };
  }
}

/// Kartın tamamı tek büyük düğmedir: yardım türü seçimi ve konum onayı
/// ekranını açar. Onay olmadan konum gönderilmez.
class _AskHelpCard extends StatelessWidget {
  final bool noVolunteer;

  const _AskHelpCard({required this.noVolunteer});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final design = AppDesign.of(context);
    final description = noVolunteer ? helpCardNoVolunteer : helpCardDescription;
    void open() => context.push(AppRoutes.help);
    final minHeight = MediaQuery.sizeOf(context).height * 0.45;
    return Semantics(
      container: true,
      button: true,
      label: 'Gönüllüden yardım iste',
      hint: description,
      onTap: open,
      excludeSemantics: true,
      child: HeroCard(
        onTap: open,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight.clamp(240, 520)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.handshake, size: 80, color: design.onHero),
              const SizedBox(height: AppSpace.s2),
              // Çok büyük yazıda kelime ortadan bölünmesin: başlık satıra
              // sığacak kadar küçülür (açıklama yazısı küçülmez).
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Gönüllüden\nYardım İste',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: design.onHero,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.s2),
              Text(
                description,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: design.onHero,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sürmekte olan (ya da yeni biten) talebin takibi.
class _RequestTrackingCard extends ConsumerWidget {
  final HelpSessionState session;
  final bool demo;

  const _RequestTrackingCard({required this.session, required this.demo});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final request = session.request!;
    final status = request.status;
    final controller = ref.read(helpSessionProvider.notifier);
    final matched = request.acceptedBy != null;
    final demoVolunteer = demo
        ? demoVolunteerFor(
            request,
            demoVolunteerUid: DemoAuthService.demoUids[UserRole.volunteer]!,
            simulated: ref.read(demoSimulatedVolunteersProvider),
          )
        : null;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Yardım talebin',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: AppSpace.s1),
            Semantics(
              liveRegion: true,
              child: StatusLine(
                kind: switch (status) {
                  HelpStatus.accepted ||
                  HelpStatus.completed => StatusKind.good,
                  HelpStatus.expired => StatusKind.warning,
                  _ => StatusKind.info,
                },
                text: helpStatusMessage(status, demo: demo),
                style: theme.textTheme.titleMedium,
              ),
            ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.category_outlined,
              text: 'Yardım türü: ${request.type.label}.',
            ),
            StatusLine(
              kind: matched ? StatusKind.good : StatusKind.info,
              icon: matched ? Icons.how_to_reg : Icons.person_search,
              text: matched
                  ? '${demo ? 'Demo: ' : ''}Eşleşen gönüllü: '
                        '${request.volunteerName ?? 'bir gönüllü'}'
                        '${request.etaMinutes == null ? '' : ', yaklaşık ${request.etaMinutes} dakikada yanında'}'
                        '${demo ? ' (simüle edildi)' : ''}.'
                  : 'Eşleşen gönüllü: henüz yok.',
            ),
            if (session.sharingLocation)
              const StatusLine(
                kind: StatusKind.info,
                icon: Icons.share_location,
                text:
                    'Konumun şu an yalnızca kabul eden gönüllüyle '
                    'paylaşılıyor.',
              ),
            if (session.note != null)
              StatusLine(kind: StatusKind.warning, text: session.note!),
            const SizedBox(height: AppSpace.s2),
            if (!status.isFinished) ...[
              if (status == HelpStatus.accepted) ...[
                FilledButton.icon(
                  onPressed: controller.complete,
                  icon: const Icon(Icons.check),
                  label: const Text('Yardım tamamlandı'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                ),
                const SizedBox(height: AppSpace.s1),
              ],
              OutlinedButton.icon(
                onPressed: controller.cancel,
                icon: const Icon(Icons.close),
                label: const Text(
                  'İptal Et',
                  semanticsLabel: 'Yardım talebini iptal et',
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
              ),
              if (demo &&
                  status == HelpStatus.open &&
                  demoVolunteer != null) ...[
                const SizedBox(height: AppSpace.s1),
                OutlinedButton.icon(
                  onPressed: () => ref
                      .read(helpServiceProvider)
                      .accept(
                        request.id,
                        demoVolunteer,
                        volunteerName: demoVolunteerName,
                        etaMinutes: demoVolunteerEtaMinutes,
                      ),
                  icon: const Icon(Icons.science_outlined),
                  label: const Text('Demo: bir gönüllü kabul etsin'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                ),
              ],
            ] else
              FilledButton(
                onPressed: controller.clear,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                child: const Text('Yeni talep oluştur'),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Konumunuz yalnızca onayınızla paylaşılır" notu; dokununca kısa
/// gizlilik açıklaması açılır.
class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  Future<void> _show(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AccessibleDialog(
      title: 'Konum gizliliği',
      content: const [Text(privacyLocationText)],
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Tamam'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(AppRadius.control);
    return Semantics(
      container: true,
      button: true,
      label: 'Konumun yalnızca onayınla paylaşılır. Ayrıntıları göster.',
      onTap: () => _show(context),
      excludeSemantics: true,
      child: Material(
        color: scheme.surfaceContainerHighest,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: () => _show(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s2,
                vertical: AppSpace.s1 + 4,
              ),
              child: Row(
                children: [
                  Icon(Icons.lock_outline, color: scheme.onSurface),
                  const SizedBox(width: AppSpace.s1 + 4),
                  Expanded(
                    child: Text(
                      'Konumun yalnızca onayınla paylaşılır',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  Icon(Icons.info_outline, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
