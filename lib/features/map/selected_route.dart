import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../backend/backend_providers.dart';
import '../../core/settings/app_settings.dart';
import '../route_comparison/route_plan.dart';

/// Kullanıcının en son oluşturduğu (seçtiği) rota. Harita sekmesi bunu
/// çizer; "Sesli Yönlendirme" bu rotayla navigasyonu başlatır.
class SelectedRoute {
  final String startId;
  final String targetId;
  final RouteKind kind;

  const SelectedRoute({
    required this.startId,
    required this.targetId,
    this.kind = RouteKind.accessible,
  });

  @override
  bool operator ==(Object other) =>
      other is SelectedRoute &&
      other.startId == startId &&
      other.targetId == targetId &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(startId, targetId, kind);
}

final selectedRouteProvider =
    NotifierProvider<SelectedRouteController, SelectedRoute?>(
      SelectedRouteController.new,
    );

class SelectedRouteController extends Notifier<SelectedRoute?> {
  @override
  SelectedRoute? build() => null;

  void select(String startId, String targetId, {RouteKind? kind}) {
    state = SelectedRoute(
      startId: startId,
      targetId: targetId,
      kind: kind ?? RouteKind.accessible,
    );
  }

  void clear() => state = null;
}

/// Seçili rotanın güncel hesabı (onaylı engeller ve "merdivenden kaçın"
/// ayarı dahil). Rota yoksa ya da artık bulunamıyorsa null.
final selectedRoutePlanProvider = Provider<(SelectedRoute, RoutePlan)?>((ref) {
  final selected = ref.watch(selectedRouteProvider);
  if (selected == null) return null;
  final graph = ref.watch(routingGraphProvider);
  if (!graph.nodes.containsKey(selected.startId) ||
      !graph.nodes.containsKey(selected.targetId)) {
    return null;
  }
  final plan = RoutePlan.compute(
    graph,
    selected.startId,
    selected.targetId,
    avoidStairs: ref.watch(settingsProvider.select((s) => s.avoidStairs)),
  );
  return plan.found ? (selected, plan) : null;
});
