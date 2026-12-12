import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/text/turkish_text.dart';
import '../../core/theme/app_theme.dart';
import '../../guidance/instruction_generator.dart';
import '../../guidance/where_am_i.dart';
import '../../location/geo_utils.dart';
import '../../models/campus_graph.dart';
import '../../routing/dijkstra.dart';
import '../map/map_screen.dart';

/// Gönüllüden öğrenciye kampüs yollarında en kısa yol.
class VolunteerRoute {
  /// Gönüllü -> yol düğümleri -> öğrenci.
  final List<GeoPoint> points;
  final double meters;

  const VolunteerRoute(this.points, this.meters);

  int get minutes => (meters / walkingSpeedMetersPerSecond / 60).ceil();
}

/// [from] (gönüllü) ve [to] (öğrenci) en yakın düğümlere bağlanır; arası
/// kampüs yollarında en kısa yoldur (gönüllü gören bir öğrenci olduğu
/// için erişilebilirlik cezası yok; kapalı yollar yine atlanır).
VolunteerRoute? volunteerRoute(CampusGraph graph, GeoPoint from, GeoPoint to) {
  final a = nearestNode(graph, from);
  final b = nearestNode(graph, to);
  if (a == null || b == null) return null;
  final route = findRoute(graph, a.$1.id, b.$1.id, (e) => e.lengthMeters);
  if (!route.found) return null;
  return VolunteerRoute([
    from,
    for (final id in route.nodeIds) graph.nodes[id]!.point,
    to,
  ], a.$2 + route.lengthMeters + b.$2);
}

/// Sade harita: gönüllü (mavi nokta), öğrenci (kırmızı nokta) ve aradaki
/// yol. Öğrencinin kesin konumu henüz gelmediyse [precise] false'tur ve
/// yaklaşık bölge halka olarak gösterilir. Ekran okuyucu haritayı tek
/// cümle olarak okur.
class VolunteerRouteMap extends ConsumerWidget {
  final CampusGraph graph;
  final GeoPoint? volunteer;
  final GeoPoint student;
  final bool precise;
  final VolunteerRoute? route;

  const VolunteerRouteMap({
    super.key,
    required this.graph,
    required this.volunteer,
    required this.student,
    required this.precise,
    required this.route,
  });

  static LatLng _ll(GeoPoint p) => LatLng(p.latitude, p.longitude);

  String _summary() {
    final parts = <String>['Harita.'];
    final r = route;
    if (volunteer == null) {
      parts.add('Konumun alınamadı; yalnızca öğrencinin yeri gösteriliyor.');
    } else if (r != null) {
      parts.add(
        'Öğrenciye giden yol çiziliyor: ${approximateDistance(r.meters)}, '
        'yürüyerek yaklaşık ${r.minutes} dakika.',
      );
    }
    parts.add(
      precise
          ? 'Öğrencinin konumu kırmızı noktayla gösteriliyor.'
          : 'Öğrencinin kesin konumu henüz paylaşılmadı; yaklaşık bölgesi '
                'gösteriliyor.',
    );
    return parts.join(' ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final design = AppDesign.of(context);
    final scheme = Theme.of(context).colorScheme;
    final tiles = ref.watch(mapTilesEnabledProvider);
    final r = route;
    final points = r == null
        ? <LatLng>[_ll(student), if (volunteer != null) _ll(volunteer!)]
        : [for (final p in r.points) _ll(p)];
    final radius = BorderRadius.circular(AppRadius.card);
    return Semantics(
      container: true,
      image: true,
      label: _summary(),
      excludeSemantics: true,
      child: SizedBox(
        height: 240,
        child: ClipRRect(
          borderRadius: radius,
          child: FlutterMap(
            options: MapOptions(
              backgroundColor: scheme.surfaceContainerHighest,
              initialCameraFit: points.length < 2
                  ? null
                  : CameraFit.coordinates(
                      coordinates: points,
                      padding: const EdgeInsets.all(36),
                      maxZoom: 18,
                    ),
              initialCenter: _ll(student),
              initialZoom: 17,
              // Kart içinde sayfa kaydırmasıyla çakışmasın.
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
              ),
            ),
            children: [
              if (tiles)
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.engelsiz_kampus',
                ),
              PolylineLayer(
                polylines: [
                  for (final edge in graph.edges)
                    Polyline(
                      points: [
                        _ll(graph.nodes[edge.fromNodeId]!.point),
                        _ll(graph.nodes[edge.toNodeId]!.point),
                      ],
                      strokeWidth: 3,
                      color: scheme.outline.withValues(alpha: 0.45),
                    ),
                ],
              ),
              if (r != null)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: points,
                      strokeWidth: 7,
                      gradientColors: design.routeLine,
                      borderStrokeWidth: 2,
                      borderColor: Colors.white,
                    ),
                  ],
                ),
              if (!precise)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: _ll(student),
                      radius: 110,
                      useRadiusInMeter: true,
                      color: scheme.error.withValues(alpha: 0.12),
                      borderColor: scheme.error.withValues(alpha: 0.6),
                      borderStrokeWidth: 2,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _ll(student),
                    width: 26,
                    height: 26,
                    child: _Dot(color: scheme.error),
                  ),
                  if (volunteer != null)
                    Marker(
                      point: _ll(volunteer!),
                      width: 22,
                      height: 22,
                      child: const _Dot(color: AppColors.blue),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;

  const _Dot({required this.color});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 3),
      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 4)],
    ),
  );
}
