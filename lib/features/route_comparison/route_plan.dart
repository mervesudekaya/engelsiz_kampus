import 'package:flutter/foundation.dart';

import '../../core/text/turkish_text.dart';
import '../../models/campus_graph.dart';
import '../../routing/dijkstra.dart';
import '../../routing/route_comparator.dart';
import '../../routing/route_cost.dart';

/// Kullanıcının seçebileceği iki rota türü.
enum RouteKind {
  shortest('kisa', 'En kısa rota'),
  accessible('erisilebilir', 'Erişilebilir rota');

  /// Adres satırında (go_router) kullanılan kısa ad.
  final String slug;
  final String label;

  const RouteKind(this.slug, this.label);

  static RouteKind? fromSlug(String? slug) =>
      values.where((k) => k.slug == slug).firstOrNull;
}

/// Bir başlangıç-hedef çifti için hesaplanan iki rota ve karşılaştırması.
/// Ekranlar rota motorunu doğrudan çağırmak yerine bunu kullanır.
class RoutePlan {
  final RouteResult shortest;
  final RouteResult accessible;

  /// Rotalardan biri yoksa null.
  final RouteComparison? comparison;

  /// Rota bulunamadıysa kullanıcıya gösterilecek neden; bulunduysa null.
  final String? failureMessage;

  const RoutePlan._({
    required this.shortest,
    required this.accessible,
    this.comparison,
    this.failureMessage,
  });

  factory RoutePlan.compute(
    CampusGraph graph,
    String startId,
    String targetId, {
    required bool avoidStairs,
  }) {
    final settings = RouteCostSettings(avoidStairs: avoidStairs);
    final shortest = findRoute(
      graph,
      startId,
      targetId,
      (e) => shortestCost(e, settings),
    );
    final accessible = findRoute(
      graph,
      startId,
      targetId,
      (e) => accessibleCost(e, settings),
    );

    if (startId == targetId) {
      return RoutePlan._(
        shortest: shortest,
        accessible: accessible,
        failureMessage:
            'Başlangıç ve hedef aynı nokta. Farklı bir hedef seçin.',
      );
    }
    if (!shortest.found || !accessible.found) {
      final message = shortest.failureMessage ?? accessible.failureMessage!;
      return RoutePlan._(
        shortest: shortest,
        accessible: accessible,
        failureMessage:
            avoidStairs && shortest.failureReason == RouteFailureReason.noPath
            ? '$message "Merdivenden kesinlikle kaçın" ayarını kapatırsanız '
                  'merdivenli bir yol bulunabilir.'
            : message,
      );
    }
    return RoutePlan._(
      shortest: shortest,
      accessible: accessible,
      comparison: compareRoutes(shortest, accessible),
    );
  }

  bool get found => failureMessage == null;

  RouteResult route(RouteKind kind) =>
      kind == RouteKind.shortest ? shortest : accessible;

  RouteStats stats(RouteKind kind) =>
      kind == RouteKind.shortest ? comparison!.first : comparison!.second;

  /// İki rota aynı düğümlerden mi geçiyor?
  bool get routesAreSame => listEquals(shortest.nodeIds, accessible.nodeIds);

  /// Karşılaştırmayı tek cümleyle anlatır, ör. "Erişilebilir rota 110 metre
  /// daha uzun ama merdiven içermiyor."
  String get explanation {
    final c = comparison;
    if (c == null) return failureMessage ?? '';

    if (routesAreSame) {
      final obstacles = obstacleSummary(c.first);
      return obstacles.isEmpty
          ? 'En kısa rota aynı zamanda erişilebilir rota; yolda merdiven, '
                'bordür, kesintili kılavuz yüzey veya araç geçişi yok.'
          : 'En kısa rota aynı zamanda erişilebilir rota. Yolda dikkat '
                'edilecekler: ${joinTurkish(obstacles)}.';
    }

    final gains = <String>[];
    final losses = <String>[];
    void compare(
      int shortestCount,
      int accessibleCount,
      String none,
      String fewer,
      String more,
    ) {
      final diff = accessibleCount - shortestCount;
      if (accessibleCount == 0 && shortestCount > 0) {
        gains.add(none);
      } else if (diff < 0) {
        gains.add('${-diff} $fewer');
      } else if (diff > 0) {
        losses.add('$diff $more');
      }
    }

    compare(
      c.first.stairs,
      c.second.stairs,
      'merdiven içermiyor',
      'basamak daha az merdiven içeriyor',
      'basamak daha fazla merdiven içeriyor',
    );
    compare(
      c.first.curbs,
      c.second.curbs,
      'bordür içermiyor',
      'bordür daha az içeriyor',
      'bordür daha fazla içeriyor',
    );
    compare(
      c.first.brokenTactileSegments,
      c.second.brokenTactileSegments,
      'kesintili kılavuz yüzey içermiyor',
      'kesintili kılavuz yüzey bölümü daha az içeriyor',
      'kesintili kılavuz yüzey bölümü daha fazla içeriyor',
    );
    compare(
      c.first.vehicleCrossings,
      c.second.vehicleCrossings,
      'araç geçişi içermiyor',
      'araç geçişi daha az içeriyor',
      'araç geçişi daha fazla içeriyor',
    );

    final extra = c.extraDistanceMeters.round();
    final lengthPart = extra > 0
        ? 'Erişilebilir rota $extra metre daha uzun'
        : extra == 0
        ? 'Erişilebilir rota aynı uzunlukta'
        : 'Erişilebilir rota ${-extra} metre daha kısa';
    final connector = extra > 0 ? 'ama' : 've';
    final sentence = gains.isEmpty
        ? '$lengthPart.'
        : '$lengthPart $connector ${joinTurkish(gains)}.';
    return losses.isEmpty
        ? sentence
        : '$sentence Buna karşılık ${joinTurkish(losses)}.';
  }
}

/// Bir rotadaki engellerin kısa listesi, ör. ["12 basamak merdiven", "1 bordür"].
List<String> obstacleSummary(RouteStats s) => [
  if (s.stairs > 0) '${s.stairs} basamak merdiven',
  if (s.curbs > 0) '${s.curbs} bordür',
  if (s.brokenTactileSegments > 0)
    '${s.brokenTactileSegments} kesintili kılavuz yüzey bölümü',
  if (s.vehicleCrossings > 0) '${s.vehicleCrossings} araç geçişi',
];
