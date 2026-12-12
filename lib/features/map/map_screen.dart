import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/campus_graph_provider.dart';
import '../../core/router/app_routes.dart';
import '../../core/text/turkish_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/hero_card.dart';
import '../../core/widgets/tab_widgets.dart';
import '../../location/location_service.dart';
import '../../models/campus_graph.dart';
import '../about/about_screen.dart';
import '../home/home_providers.dart';
import '../route_comparison/route_plan.dart';
import 'selected_route.dart';

/// Harita karoları (OpenStreetMap) indirilsin mi? Testlerde ağa çıkılmasın
/// diye kapatılır.
final mapTilesEnabledProvider = Provider<bool>((ref) => true);

/// OSM karo sunucusunun kullanım kuralı: uygulama kendini tanıtmalı.
const _userAgentPackageName = 'com.example.engelsiz_kampus';

/// Seçili rotanın tek satırlık özeti, ör.
/// "Kütüphane Girişi · 390 m · yaklaşık 6 dk · merdivensiz".
String routeCardSummary(
  CampusGraph graph,
  SelectedRoute route,
  RoutePlan plan,
) {
  final stats = plan.stats(route.kind);
  final target = graph.nodes[route.targetId]?.name ?? route.targetId;
  final minutes = stats.distanceMeters / walkingSpeedMetersPerSecond / 60;
  final time = minutes < 1 ? '1 dk\'dan az' : 'yaklaşık ${minutes.round()} dk';
  final stairs = stats.stairs == 0
      ? 'merdivensiz'
      : '${stats.stairs} basamak merdiven';
  return '$target · ${stats.distanceMeters.round()} m · $time · $stairs';
}

/// Ekran okuyucunun haritayı tek öğe olarak okuduğu özet.
String mapSemanticsSummary({
  required CampusGraph graph,
  required (SelectedRoute, RoutePlan)? route,
  required LocationFix? fix,
}) {
  final parts = <String>['Kampüs haritası.'];
  if (route == null) {
    parts.add('Henüz rota seçilmedi.');
  } else {
    final (selected, plan) = route;
    final target = graph.nodes[selected.targetId]?.name ?? selected.targetId;
    final meters = plan.stats(selected.kind).distanceMeters.round();
    final kind = selected.kind == RouteKind.accessible
        ? 'erişilebilir'
        : 'en kısa';
    parts.add('Hedef: $target. $meters metrelik $kind rota gösteriliyor.');
  }
  parts.add(
    fix == null
        ? 'Konumunuz alınamadı.'
        : 'Konumunuz mavi noktayla gösteriliyor.',
  );
  return parts.join(' ');
}

/// Harita & Rota sekmesi.
class MapScreen extends ConsumerWidget {
  const MapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final graph = ref.watch(campusGraphProvider).requireValue;
    final route = ref.watch(selectedRoutePlanProvider);
    final height = MediaQuery.sizeOf(context).height;
    final theme = Theme.of(context);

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
            const TabPageTitle('Harita & Rota'),
            const SizedBox(height: AppSpace.s2),
            SizedBox(
              height: (height * 0.4).clamp(200.0, 480.0),
              child: CampusMapCard(graph: graph, route: route),
            ),
            const SizedBox(height: AppSpace.s1 / 2),
            Text(
              osmAttribution,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpace.s2),
            _CreateRouteCard(
              summary: route == null
                  ? null
                  : routeCardSummary(graph, route.$1, route.$2),
              onCreate: () => context.push(AppRoutes.pickTarget),
              onVoiceGuidance: () {
                if (route == null) {
                  context.push(AppRoutes.pickTarget);
                } else {
                  final (selected, _) = route;
                  context.push(
                    AppRoutes.navigate(
                      selected.startId,
                      selected.targetId,
                      selected.kind.slug,
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Köşeleri yuvarlatılmış kart içinde kampüs haritası: seçili rota,
/// başlangıç / hedef işaretleri, kullanıcının konumu ve doğruluk çemberi.
class CampusMapCard extends ConsumerStatefulWidget {
  final CampusGraph graph;
  final (SelectedRoute, RoutePlan)? route;

  const CampusMapCard({super.key, required this.graph, required this.route});

  @override
  ConsumerState<CampusMapCard> createState() => _CampusMapCardState();
}

class _CampusMapCardState extends ConsumerState<CampusMapCard> {
  final _controller = MapController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  LatLng _latLng(String nodeId) {
    final node = widget.graph.nodes[nodeId]!;
    return LatLng(node.latitude, node.longitude);
  }

  Future<void> _goToMyLocation() async {
    var fix = ref.read(homeLocationProvider).value?.fix;
    if (fix == null) {
      try {
        fix = (await ref.read(homeLocationProvider.notifier).refresh()).fix;
      } catch (_) {
        fix = null;
      }
    }
    if (!mounted) return;
    if (fix == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Konum alınamadı.')));
      return;
    }
    _controller.move(LatLng(fix.point.latitude, fix.point.longitude), 18);
  }

  @override
  Widget build(BuildContext context) {
    final design = AppDesign.of(context);
    final scheme = Theme.of(context).colorScheme;
    final tiles = ref.watch(mapTilesEnabledProvider);
    final fix = ref.watch(homeLocationProvider).value?.fix;
    final route = widget.route;
    final routePoints = route == null
        ? const <LatLng>[]
        : [for (final id in route.$2.route(route.$1.kind).nodeIds) _latLng(id)];
    final fitPoints = routePoints.isNotEmpty
        ? routePoints
        : [
            for (final node in widget.graph.nodes.values)
              LatLng(node.latitude, node.longitude),
          ];
    final userPoint = fix == null
        ? null
        : LatLng(fix.point.latitude, fix.point.longitude);
    final summary = mapSemanticsSummary(
      graph: widget.graph,
      route: route,
      fix: fix,
    );

    final radius = BorderRadius.circular(AppRadius.card);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: scheme.outlineVariant, width: 1.5),
        boxShadow: design.cardShadow,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned.fill(
              child: Semantics(
                container: true,
                image: true,
                label: summary,
                excludeSemantics: true,
                child: FlutterMap(
                  // Rota değişince kamera yeni rotaya sığdırılsın.
                  key: ValueKey(route?.$1),
                  mapController: _controller,
                  options: MapOptions(
                    backgroundColor: scheme.surfaceContainerHighest,
                    initialCameraFit: fitPoints.length < 2
                        ? null
                        : CameraFit.coordinates(
                            coordinates: fitPoints,
                            padding: const EdgeInsets.all(40),
                            maxZoom: 18,
                          ),
                    initialCenter: fitPoints.isEmpty
                        ? const LatLng(0, 0)
                        : fitPoints.first,
                    initialZoom: 17,
                  ),
                  children: [
                    if (tiles)
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: _userAgentPackageName,
                      ),
                    // Kampüs yolları: karolar yüklenmese (internet yok)
                    // de kampüs görünsün.
                    PolylineLayer(
                      polylines: [
                        for (final edge in widget.graph.edges)
                          Polyline(
                            points: [
                              _latLng(edge.fromNodeId),
                              _latLng(edge.toNodeId),
                            ],
                            strokeWidth: 4,
                            color: scheme.outline.withValues(alpha: 0.55),
                          ),
                      ],
                    ),
                    if (routePoints.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: routePoints,
                            strokeWidth: 7,
                            gradientColors: design.routeLine,
                            borderStrokeWidth: 2,
                            borderColor: Colors.white,
                          ),
                        ],
                      ),
                    if (userPoint != null && fix?.accuracyMeters != null)
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: userPoint,
                            radius: fix!.accuracyMeters!,
                            useRadiusInMeter: true,
                            color: AppColors.blue.withValues(alpha: 0.15),
                            borderColor: AppColors.blue.withValues(alpha: 0.5),
                            borderStrokeWidth: 1.5,
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        if (routePoints.isNotEmpty) ...[
                          Marker(
                            point: routePoints.first,
                            width: 24,
                            height: 24,
                            child: _Dot(
                              fill: Colors.white,
                              border: design.routeLine.first,
                              borderWidth: 6,
                            ),
                          ),
                          Marker(
                            point: routePoints.last,
                            width: 26,
                            height: 26,
                            child: _Dot(
                              fill: design.routeLine.last,
                              border: Colors.white,
                              borderWidth: 3,
                            ),
                          ),
                        ],
                        if (userPoint != null)
                          Marker(
                            point: userPoint,
                            width: 20,
                            height: 20,
                            child: const _Dot(
                              fill: AppColors.blue,
                              border: Colors.white,
                              borderWidth: 3,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: AppSpace.s1 + 4,
              bottom: AppSpace.s1 + 4,
              child: _MyLocationButton(onPressed: _goToMyLocation),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color fill;
  final Color border;
  final double borderWidth;

  const _Dot({
    required this.fill,
    required this.border,
    required this.borderWidth,
  });

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: fill,
      shape: BoxShape.circle,
      border: Border.all(color: border, width: borderWidth),
      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 4)],
    ),
  );
}

/// Sağ alttaki küçük yuvarlak "Konumuma dön" düğmesi (48 dp).
class _MyLocationButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _MyLocationButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      shape: CircleBorder(side: BorderSide(color: scheme.outlineVariant)),
      elevation: 2,
      child: IconButton(
        onPressed: onPressed,
        tooltip: 'Konumuma dön',
        icon: Icon(Icons.my_location, color: scheme.primary),
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      ),
    );
  }
}

/// "Rota Oluştur" kartı: dokununca hedef seçme açılır; "Sesli Yönlendirme"
/// seçili rota varsa aktif navigasyonu başlatır, yoksa hedef seçtirir.
class _CreateRouteCard extends StatelessWidget {
  final String? summary;
  final VoidCallback onCreate;
  final VoidCallback onVoiceGuidance;

  const _CreateRouteCard({
    required this.summary,
    required this.onCreate,
    required this.onVoiceGuidance,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final design = AppDesign.of(context);
    final description =
        summary ?? 'Sesle veya dokunarak erişilebilir rota başlat';
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            button: true,
            label: summary == null
                ? 'Rota oluştur. Hedef seçmek için dokunun.'
                : 'Rota oluştur. Seçili rota: $summary. Yeni hedef seçmek '
                      'için dokunun.',
            onTap: onCreate,
            excludeSemantics: true,
            child: InkWell(
              onTap: onCreate,
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s1),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: design.heroButtonBackground,
                      child: Icon(
                        Icons.navigation,
                        size: 34,
                        color: design.heroButtonForeground,
                      ),
                    ),
                    const SizedBox(height: AppSpace.s2),
                    Text(
                      'Rota Oluştur',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: design.onHero,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpace.s1),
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
          ),
          const SizedBox(height: AppSpace.s2),
          HeroButton(
            label: 'Sesli Yönlendirme',
            icon: Icons.record_voice_over,
            semanticsLabel: summary == null
                ? 'Sesli yönlendirme. Önce hedef seçmeniz istenir.'
                : 'Sesli yönlendirme. Seçili rotayla sesli navigasyonu '
                      'başlatır.',
            onPressed: onVoiceGuidance,
          ),
        ],
      ),
    );
  }
}
