import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/reports/report_outbox.dart';
import '../../core/data/campus_graph_provider.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/service_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/hero_card.dart';
import '../../core/widgets/status_line.dart';
import '../../core/widgets/tab_widgets.dart';
import '../../guidance/tts_service.dart';
import 'home_providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queuedReports = ref.watch(reportOutboxProvider).length;
    final recent = ref.watch(recentTargetsProvider);
    final graph = ref.watch(campusGraphProvider).value;
    final recentNodes = [for (final id in recent) ?graph?.nodes[id]];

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
            const _Header(),
            const SizedBox(height: AppSpace.s3),
            const _WhereAmICard(),
            const SizedBox(height: AppSpace.s3),
            _SearchField(onTap: () => context.push(AppRoutes.pickTarget)),
            if (queuedReports > 0) ...[
              const SizedBox(height: AppSpace.s2),
              // Gönderilemeyen bildirim, kullanıcı fark etsin diye ana
              // sayfada da açıkça söylenir.
              StatusLine(
                kind: StatusKind.warning,
                icon: Icons.cloud_off,
                text:
                    '$queuedReports engel bildirimi henüz GÖNDERİLMEDİ. '
                    'Bildir sekmesinden yeniden deneyebilirsiniz.',
              ),
            ],
            if (recentNodes.isNotEmpty) ...[
              const SizedBox(height: AppSpace.s3),
              const SectionTitle('Son hedefler'),
              const SizedBox(height: AppSpace.s1),
              for (final node in recentNodes) ...[
                ActionTile(
                  icon: Icons.history,
                  title: node.name,
                  semanticsLabel:
                      'Son hedef: ${node.name}. Bu hedefe rota oluşturmak '
                      'için dokunun.',
                  onTap: () => context.push(AppRoutes.pickStartFor(node.id)),
                ),
                const SizedBox(height: AppSpace.s1),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Üst bilgi: logo, uygulama adı, veri kaynağı ve GPS rozeti.
class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final demo = ref.watch(campusGraphIsDemoProvider);
    // Alt başlık veriden gelir: uydurma veriyle "Kuzeykent" yazmak yanıltır.
    final subtitle = demo ? 'Demo kampüs · uydurma veri' : 'Kuzeykent Kampüsü';
    final top = Row(
      children: [
        const AppLogo(height: 48),
        const SizedBox(width: AppSpace.s1),
        Expanded(
          child: Semantics(
            header: true,
            label: 'Engelsiz Kampüs. $subtitle',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Engelsiz Kampüs',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    // Rozet ayrı satırda: büyük yazıda başlıkla yarışıp taşmasın.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        top,
        const SizedBox(height: AppSpace.s1),
        const _GpsBadge(),
      ],
    );
  }
}

/// Gerçek konum izni / servis durumuna göre "GPS Aktif" veya "GPS Kapalı".
/// Renk tek başına bilgi taşımaz: ikon ve yazı da değişir.
class _GpsBadge extends ConsumerWidget {
  const _GpsBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = ref.watch(homeLocationProvider).value;
    return switch (location) {
      null => const StatusBadge(
        icon: Icons.gps_not_fixed,
        text: 'GPS …',
        semanticsLabel: 'GPS durumu denetleniyor',
        liveRegion: true,
      ),
      HomeLocation(gpsActive: true) => const StatusBadge(
        icon: Icons.gps_fixed,
        text: 'GPS Aktif',
        tone: BadgeTone.good,
        semanticsLabel: 'GPS aktif',
        liveRegion: true,
      ),
      _ => const StatusBadge(
        icon: Icons.gps_off,
        text: 'GPS Kapalı',
        tone: BadgeTone.off,
        semanticsLabel: 'GPS kapalı',
        liveRegion: true,
      ),
    };
  }
}

/// Büyük "Neredeyim?" kartı: en yakın kayıtlı nokta ve uzaklık (gerçek
/// konumdan) ya da "Konum alınamadı". "Sesli Dinle" konumu yenileyip okur.
class _WhereAmICard extends ConsumerWidget {
  const _WhereAmICard();

  Future<void> _listen(WidgetRef ref) async {
    final tts = ref.read(ttsServiceProvider);
    final HomeLocation location;
    try {
      location = await ref.read(homeLocationProvider.notifier).refresh();
    } catch (_) {
      tts.speak('Konum alınamadı.', priority: SpeechPriority.info, force: true);
      return;
    }
    tts.speak(location.spokenText, priority: SpeechPriority.info, force: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final design = AppDesign.of(context);
    final state = ref.watch(homeLocationProvider);
    final location = state.value;
    final loading = state.isLoading && location == null;
    final text = loading
        ? 'Konum alınıyor…'
        : (location?.shortText ?? 'Konum alınamadı');

    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.my_location, size: 28),
              const SizedBox(width: AppSpace.s1),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Neredeyim?',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: design.onHero,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s1),
          Semantics(
            liveRegion: true,
            child: Text(
              text,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: design.onHero,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s2),
          HeroButton(
            label: 'Sesli Dinle',
            icon: Icons.volume_up,
            semanticsLabel: 'Sesli dinle. Konumunuzu yeniden alıp sesli okur.',
            onPressed: () => _listen(ref),
          ),
          const SizedBox(height: AppSpace.s1),
          OutlinedButton(
            onPressed: () => context.push(AppRoutes.whereAmI),
            style: OutlinedButton.styleFrom(
              foregroundColor: design.onHero,
              side: BorderSide(color: design.onHero, width: 1.5),
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text(
              'Ayrıntılar',
              semanticsLabel:
                  'Neredeyim ayrıntıları. En yakın nokta ve yer işaretini '
                  'ayrı ekranda gösterir.',
            ),
          ),
        ],
      ),
    );
  }
}

/// "Nereye gitmek istiyorsunuz?" arama kutusu görünümlü buton; hedef
/// seçme ekranını açar.
class _SearchField extends StatelessWidget {
  final VoidCallback onTap;

  const _SearchField({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final design = AppDesign.of(context);
    final radius = BorderRadius.circular(AppRadius.control);
    return Semantics(
      button: true,
      label: 'Nereye gitmek istiyorsunuz? Hedef seçmek için dokunun.',
      excludeSemantics: true,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: radius,
          border: Border.all(color: scheme.outline),
          boxShadow: design.cardShadow,
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.s2,
                  vertical: AppSpace.s2,
                ),
                child: Row(
                  children: [
                    Icon(Icons.search, size: 28, color: scheme.primary),
                    const SizedBox(width: AppSpace.s2),
                    Expanded(
                      child: Text(
                        'Nereye gitmek istiyorsunuz?',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
