import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_providers.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/announcer.dart';
import '../../core/services/service_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../core/text/turkish_text.dart';
import '../../core/widgets/simple_page.dart';
import '../../guidance/where_am_i.dart';
import '../../models/campus_node.dart';
import '../../routing/route_comparator.dart';
import '../home/home_providers.dart';
import '../map/selected_route.dart';
import '../route_comparison/route_plan.dart';

/// Öğrenciye karşılaştırma tablosu yerine tek cümlelik fark, ör. "En kısa
/// yoldan 70 metre uzun ama merdiven yok." İki rota aynıysa null.
String? accessibleDifference(RoutePlan plan) {
  final c = plan.comparison;
  if (c == null || plan.routesAreSame) return null;
  final shortest = c.first;
  final accessible = c.second;
  int obstacles(RouteStats s) =>
      s.curbs + s.brokenTactileSegments + s.vehicleCrossings;
  final benefit = accessible.stairs == 0 && shortest.stairs > 0
      ? 'merdiven yok'
      : accessible.stairs < shortest.stairs
      ? 'daha az merdiven var'
      : obstacles(accessible) < obstacles(shortest)
      ? 'daha az engel var'
      : null;
  final extra = c.extraDistanceMeters.round();
  if (extra > 0) {
    return benefit == null
        ? 'En kısa yoldan $extra metre uzun.'
        : 'En kısa yoldan $extra metre uzun ama $benefit.';
  }
  return benefit == null ? null : 'En kısa yol kadar ama $benefit.';
}

/// "Kütüphane Girişi için erişilebilir rota bulundu. 390 metre, yaklaşık
/// 6 dakika." ve gerekiyorsa fark ve merdiven uyarısı.
String routeFoundSentence(CampusNode target, RoutePlan plan) {
  final stats = plan.stats(RouteKind.accessible);
  return [
    '${target.name} için erişilebilir rota bulundu.',
    '${formatMeters(stats.distanceMeters)}, '
        '${formatWalkingTime(stats.distanceMeters)}.',
    ?accessibleDifference(plan),
    if (stats.stairs > 0)
      'Dikkat: bu yolda ${stats.stairs} basamak merdiven var.',
  ].join(' ');
}

sealed class _State {
  const _State();
}

class _Locating extends _State {
  const _Locating();
}

class _NoStart extends _State {
  final String message;

  const _NoStart(this.message);
}

class _Ready extends _State {
  final String startId;

  const _Ready(this.startId);
}

/// Hedef bulunduktan sonraki tek ekran: rota özeti ve iki büyük düğme,
/// "Rotayı Başlat" ve "Başka Yer Seç". Varsayılan olarak erişilebilir rota
/// seçilir; karşılaştırma tablosu gösterilmez.
class RouteFoundScreen extends ConsumerStatefulWidget {
  final String targetId;
  final String? startId;

  const RouteFoundScreen({super.key, required this.targetId, this.startId});

  @override
  ConsumerState<RouteFoundScreen> createState() => _RouteFoundScreenState();
}

class _RouteFoundScreenState extends ConsumerState<RouteFoundScreen> {
  _State _state = const _Locating();
  String? _spoken;

  @override
  void initState() {
    super.initState();
    final start = widget.startId;
    if (start != null) {
      _state = _Ready(start);
    } else {
      _locate();
    }
  }

  Future<void> _locate() async {
    final location = ref.read(locationServiceProvider);
    final availability = await location.ensureAvailable();
    if (!mounted) return;
    if (!availability.isAvailable) {
      setState(
        () => _state = _NoStart(
          '${availability.message} Başlangıç noktasını listeden seçin.',
        ),
      );
      return;
    }
    final fix = await location.currentFix(timeout: const Duration(seconds: 10));
    if (!mounted) return;
    final graph = ref.read(routingGraphProvider);
    final result = startNodeFromFix(fix, describeWhereAmI(graph, fix));
    setState(
      () => _state = result.nodeId == null
          ? _NoStart(result.message)
          : _Ready(result.nodeId!),
    );
  }

  void _speakOnce(String text) {
    if (_spoken == text) return;
    _spoken = text;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(announcerProvider).sayPagePurpose(text);
    });
  }

  void _start(String startId) {
    ref.read(recentTargetsProvider.notifier).add(widget.targetId);
    ref
        .read(selectedRouteProvider.notifier)
        .select(startId, widget.targetId, kind: RouteKind.accessible);
    context.pushReplacement(
      AppRoutes.navigate(startId, widget.targetId, RouteKind.accessible.slug),
    );
  }

  @override
  Widget build(BuildContext context) {
    final graph = ref.watch(routingGraphProvider);
    final target = graph.nodes[widget.targetId];
    final otherPlace = BigButton(
      label: 'Başka Yer Seç',
      icon: Icons.list,
      semanticsLabel: 'Başka yer seç. Hedef listesini açar.',
      onPressed: () => context.pushReplacement(AppRoutes.pickTarget),
    );

    if (target == null) {
      return SimplePage(
        title: 'Seçilen yer kampüs haritasında bulunamadı.',
        children: [otherPlace],
      );
    }

    final state = _state;
    switch (state) {
      case _Locating():
        return SimplePage(
          title: 'Konumunuz alınıyor, rota hesaplanıyor…',
          children: [const Spacer(), otherPlace],
        );
      case _NoStart(:final message):
        _speakOnce(message);
        return SimplePage(
          title: message,
          children: [
            Expanded(
              child: BigButtonColumn(
                fill: true,
                buttons: [
                  BigButton(
                    label: 'Başlangıç Noktasını Seç',
                    icon: Icons.my_location,
                    tone: BigButtonTone.hero,
                    semanticsLabel:
                        'Başlangıç noktasını seç. Bulunduğunuz yeri '
                        'listeden seçmek için çift dokunun.',
                    onPressed: () => context.pushReplacement(
                      AppRoutes.pickStartFor(widget.targetId),
                    ),
                  ),
                  otherPlace,
                ],
              ),
            ),
          ],
        );
      case _Ready(:final startId):
        if (startId == widget.targetId) {
          final text = 'Zaten ${target.name} yakınındasınız.';
          _speakOnce(text);
          return SimplePage(title: text, children: [otherPlace]);
        }
        final plan = RoutePlan.compute(
          graph,
          startId,
          widget.targetId,
          avoidStairs: ref.watch(settingsProvider.select((s) => s.avoidStairs)),
        );
        if (!plan.found) {
          final text = plan.failureMessage!;
          _speakOnce(text);
          return SimplePage(title: text, children: [otherPlace]);
        }
        final sentence = routeFoundSentence(target, plan);
        _speakOnce(sentence);
        return SimplePage(
          title: sentence,
          children: [
            Expanded(
              child: BigButtonColumn(
                fill: true,
                buttons: [
                  BigButton(
                    label: 'Rotayı Başlat',
                    icon: Icons.navigation,
                    tone: BigButtonTone.hero,
                    semanticsLabel:
                        'Rotayı başlat. Başlatmak için çift dokunun.',
                    onPressed: () => _start(startId),
                  ),
                  otherPlace,
                ],
              ),
            ),
          ],
        );
    }
  }
}
