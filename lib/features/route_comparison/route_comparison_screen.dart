import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_providers.dart';
import '../../core/router/app_routes.dart';
import '../../core/settings/app_settings.dart';
import '../../core/text/turkish_text.dart';
import '../../core/widgets/status_line.dart';
import '../../routing/route_comparator.dart';
import 'route_plan.dart';

/// En kısa ve erişilebilir rotayı iki kartta yan yana (dar ekranda alt alta)
/// gösterir; altında karşılaştırmayı anlatan bir cümle vardır.
class RouteComparisonScreen extends ConsumerWidget {
  final String startId;
  final String targetId;

  const RouteComparisonScreen({
    super.key,
    required this.startId,
    required this.targetId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Onaylı engellerle kapatılmış yollar dahil.
    final graph = ref.watch(routingGraphProvider);
    final avoidStairs = ref.watch(
      settingsProvider.select((s) => s.avoidStairs),
    );
    final theme = Theme.of(context);

    final start = graph.nodes[startId];
    final target = graph.nodes[targetId];
    final plan = RoutePlan.compute(
      graph,
      startId,
      targetId,
      avoidStairs: avoidStairs,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Rota karşılaştırma')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Semantics(
              header: true,
              label:
                  '${start?.name ?? startId} noktasından '
                  '${target?.name ?? targetId} noktasına rotalar',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nereden: ${start?.name ?? startId}',
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    'Nereye: ${target?.name ?? targetId}',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            if (avoidStairs) ...[
              const SizedBox(height: 8),
              const StatusLine(
                kind: StatusKind.info,
                icon: Icons.do_not_step,
                text:
                    'Merdivenden kaçınma açık: merdivenli yollar hiç '
                    'kullanılmıyor.',
              ),
            ],
            const SizedBox(height: 16),
            if (!plan.found)
              _NoRouteCard(message: plan.failureMessage!)
            else ...[
              for (final kind in RouteKind.values) ...[
                _RouteCard(
                  kind: kind,
                  stats: plan.stats(kind),
                  onShowSteps: () => context.push(
                    AppRoutes.routeSteps(startId, targetId, kind.slug),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Card(
                color: theme.colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          Icons.lightbulb_outline,
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          plan.explanation,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Süreler saniyede 1,2 metre yürüme hızına göre tahmin edilmiştir.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  final RouteKind kind;
  final RouteStats stats;
  final VoidCallback onShowSteps;

  const _RouteCard({
    required this.kind,
    required this.stats,
    required this.onShowSteps,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAccessible = kind == RouteKind.accessible;

    Widget count(String title, int value, String unit) => MergeSemantics(
      child: StatusLine(
        kind: value == 0 ? StatusKind.good : StatusKind.warning,
        text: value == 0 ? '$title: yok' : '$title: $value$unit',
      ),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Icon(
                    isAccessible ? Icons.accessible_forward : Icons.straight,
                    size: 30,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(kind.label, style: theme.textTheme.titleLarge),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.straighten,
              text: 'Mesafe: ${formatMeters(stats.distanceMeters)}',
            ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.schedule,
              text: 'Tahmini süre: ${formatWalkingTime(stats.distanceMeters)}',
            ),
            count('Merdiven', stats.stairs, ' basamak'),
            count('Bordür', stats.curbs, ''),
            count(
              'Kesintili kılavuz yüzey',
              stats.brokenTactileSegments,
              ' bölüm',
            ),
            count('Araç geçişi', stats.vehicleCrossings, ''),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: isAccessible
                  ? FilledButton(
                      onPressed: onShowSteps,
                      child: Text(
                        'Adımları göster',
                        semanticsLabel: '${kind.label}nın adımlarını göster',
                      ),
                    )
                  : OutlinedButton(
                      onPressed: onShowSteps,
                      child: Text(
                        'Adımları göster',
                        semanticsLabel: '${kind.label}nın adımlarını göster',
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoRouteCard extends StatelessWidget {
  final String message;

  const _NoRouteCard({required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: StatusLine(
                kind: StatusKind.warning,
                icon: Icons.block,
                text: 'Rota bulunamadı',
                style: theme.textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 8),
            Text(message, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => context.go(AppRoutes.pickTarget),
                icon: const Icon(Icons.search),
                label: const Text('Başka bir hedef seç'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
