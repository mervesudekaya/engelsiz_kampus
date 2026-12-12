import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_providers.dart';
import '../../core/router/app_routes.dart';
import '../../core/settings/app_settings.dart';
import '../../core/text/turkish_text.dart';
import '../../core/widgets/status_line.dart';
import '../../models/campus_edge.dart';
import '../../models/campus_node.dart';
import '../route_comparison/route_plan.dart';

/// Seçilen rotanın geçtiği noktaları sırayla, yer işaretleri ve aradaki
/// yol parçasının engelleriyle listeler. Her adım ekran okuyucuda tek
/// parça okunur.
class RouteStepsScreen extends ConsumerWidget {
  final String startId;
  final String targetId;
  final RouteKind kind;

  const RouteStepsScreen({
    super.key,
    required this.startId,
    required this.targetId,
    required this.kind,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Onaylı engellerle kapatılmış yollar dahil.
    final graph = ref.watch(routingGraphProvider);
    final avoidStairs = ref.watch(
      settingsProvider.select((s) => s.avoidStairs),
    );
    final theme = Theme.of(context);
    final plan = RoutePlan.compute(
      graph,
      startId,
      targetId,
      avoidStairs: avoidStairs,
    );

    return Scaffold(
      appBar: AppBar(title: Text('${kind.label} adımları')),
      body: SafeArea(
        top: false,
        child: !plan.found
            ? Padding(
                padding: const EdgeInsets.all(16),
                child: StatusLine(
                  kind: StatusKind.warning,
                  icon: Icons.block,
                  text: plan.failureMessage!,
                ),
              )
            : Builder(
                builder: (context) {
                  final route = plan.route(kind);
                  final nodes = route.nodeIds
                      .map((id) => graph.nodes[id]!)
                      .toList();
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: nodes.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  '${nodes.length} nokta · '
                                  '${formatMeters(route.lengthMeters)} · '
                                  '${formatWalkingTime(route.lengthMeters)}',
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: () => context.push(
                                  AppRoutes.navigate(
                                    startId,
                                    targetId,
                                    kind.slug,
                                  ),
                                ),
                                icon: const Icon(Icons.navigation_outlined),
                                label: const Text('Sesli navigasyonu başlat'),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(64),
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      final i = index - 1;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _StepCard(
                          number: i + 1,
                          node: nodes[i],
                          isFirst: i == 0,
                          isLast: i == nodes.length - 1,
                          nextEdge: i < route.edges.length
                              ? route.edges[i]
                              : null,
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final int number;
  final CampusNode node;
  final bool isFirst;
  final bool isLast;
  final CampusEdge? nextEdge;

  const _StepCard({
    required this.number,
    required this.node,
    required this.isFirst,
    required this.isLast,
    required this.nextEdge,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final role = isFirst
        ? 'Başlangıç'
        : isLast
        ? 'Varış'
        : null;
    final landmark = node.landmark;
    final edge = nextEdge;

    return MergeSemantics(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  child: Text('$number'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$number. ${node.name}${role == null ? '' : ' ($role)'}',
                      style: theme.textTheme.titleMedium,
                    ),
                    if (landmark != null && landmark.isNotEmpty)
                      StatusLine(
                        kind: StatusKind.info,
                        icon: Icons.place_outlined,
                        text: 'Yer işareti: $landmark',
                        style: theme.textTheme.bodyMedium,
                      ),
                    if (edge != null) ...[
                      const SizedBox(height: 4),
                      StatusLine(
                        kind: StatusKind.info,
                        icon: Icons.arrow_downward,
                        text:
                            'Sonraki noktaya ${formatMeters(edge.lengthMeters)}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      for (final (kind, text) in _edgeNotes(edge))
                        StatusLine(
                          kind: kind,
                          text: text,
                          style: theme.textTheme.bodyMedium,
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bir yol parçası hakkında kullanıcıya söylenecek notlar.
List<(StatusKind, String)> _edgeNotes(CampusEdge edge) => [
  if (edge.stairsCount > 0)
    (StatusKind.warning, '${edge.stairsCount} basamak merdiven'),
  if (edge.curbCount > 0) (StatusKind.warning, '${edge.curbCount} bordür'),
  if (edge.hasVehicleCrossing) (StatusKind.warning, 'Araç geçişi var'),
  if (edge.hasRamp) (StatusKind.good, 'Rampa var'),
  switch (edge.slope) {
    Slope.steep => (StatusKind.warning, 'Dik eğim'),
    Slope.mild => (StatusKind.info, 'Hafif eğim'),
    _ => null,
  },
  switch (edge.tactileSurface) {
    TactileSurface.broken => (StatusKind.warning, 'Kılavuz yüzey kesintili'),
    TactileSurface.none => (StatusKind.warning, 'Kılavuz yüzey yok'),
    TactileSurface.unknown => (StatusKind.info, 'Kılavuz yüzey bilgisi yok'),
    TactileSurface.full => null,
  },
].nonNulls.toList();
