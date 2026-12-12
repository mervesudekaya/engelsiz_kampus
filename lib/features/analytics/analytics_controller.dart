import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../backend/backend_providers.dart';
import '../../core/data/campus_graph_provider.dart';
import '../../models/campus_graph.dart';
import '../../routing/cost_profiles.dart';
import '../../routing/route_cost.dart';
import '../route_comparison/route_plan.dart';
import 'route_analysis.dart';

/// Ekrandan değiştirilebilen katsayılar.
enum Coefficient {
  stair('Merdiven cezası', 'basamak başına'),
  curb('Bordür cezası', 'bordür başına'),
  surface('Kesintili yüzey cezası', 'bölüm başına'),
  vehicle('Araç geçişi cezası', 'geçiş başına'),
  steepSlope('Dik eğim cezası', 'bölüm başına'),
  mildSlope('Hafif eğim cezası', 'bölüm başına');

  final String label;
  final String unit;

  const Coefficient(this.label, this.unit);

  static const step = 5.0;
  static const max = 300.0;

  double read(RouteCostSettings s) => switch (this) {
    stair => s.stairPenalty,
    curb => s.curbPenalty,
    surface => s.brokenTactilePenalty,
    vehicle => s.vehicleCrossingPenalty,
    steepSlope => s.steepSlopePenalty,
    mildSlope => s.mildSlopePenalty,
  };

  RouteCostSettings write(RouteCostSettings s, double value) {
    final v = value.clamp(0.0, max);
    return switch (this) {
      stair => s.copyWith(stairPenalty: v),
      curb => s.copyWith(curbPenalty: v),
      surface => s.copyWith(brokenTactilePenalty: v),
      vehicle => s.copyWith(vehicleCrossingPenalty: v),
      steepSlope => s.copyWith(steepSlopePenalty: v),
      mildSlope => s.copyWith(mildSlopePenalty: v),
    };
  }
}

class AnalyticsState {
  final CostProfile profile;
  final RouteCostSettings settings;
  final List<(String, String)> pairs;

  /// Maliyet dökümü gösterilen çift ([pairs] içindeki sıra).
  final int breakdownPair;
  final RouteKind breakdownKind;

  /// Son katsayı değişikliğinden ÖNCEKİ özet: değişikliğin etkisini
  /// göstermek için. Henüz değişiklik yoksa null.
  final AnalysisSummary? previousSummary;

  const AnalyticsState({
    required this.profile,
    required this.settings,
    required this.pairs,
    this.breakdownPair = 0,
    this.breakdownKind = RouteKind.accessible,
    this.previousSummary,
  });

  AnalyticsState copyWith({
    CostProfile? profile,
    RouteCostSettings? settings,
    List<(String, String)>? pairs,
    int? breakdownPair,
    RouteKind? breakdownKind,
    AnalysisSummary? previousSummary,
  }) => AnalyticsState(
    profile: profile ?? this.profile,
    settings: settings ?? this.settings,
    pairs: pairs ?? this.pairs,
    breakdownPair: breakdownPair ?? this.breakdownPair,
    breakdownKind: breakdownKind ?? this.breakdownKind,
    previousSummary: previousSummary ?? this.previousSummary,
  );
}

/// Demo grafta ilginç senaryoları kapsayan çiftler: merdivenli kestirme,
/// kesintili yüzey, ulaşılamayan hedef, araç geçişi, dik eğim.
const _demoPairs = [
  ('n01', 'n04'),
  ('n01', 'n06'),
  ('n01', 'n13'),
  ('n07', 'n11'),
  ('n03', 'n10'),
  ('n02', 'n05'),
];

List<(String, String)> defaultAnalysisPairs(CampusGraph graph) {
  final known = _demoPairs
      .where(
        (p) => graph.nodes.containsKey(p.$1) && graph.nodes.containsKey(p.$2),
      )
      .toList();
  if (known.length >= 2) return known;
  final ids = graph.nodes.keys.toList();
  if (ids.length < 2) return const [];
  return [for (final id in ids.skip(1).take(5)) (ids.first, id)];
}

class AnalyticsController extends Notifier<AnalyticsState> {
  @override
  AnalyticsState build() {
    final graph = ref.read(campusGraphProvider).requireValue;
    return AnalyticsState(
      profile: CostProfile.custom,
      settings: CostProfile.custom.settings,
      pairs: defaultAnalysisPairs(graph),
    );
  }

  void _changeSettings(RouteCostSettings settings, CostProfile profile) {
    if (settings == state.settings && profile == state.profile) return;
    // routeAnalysisProvider bu denetleyiciye bağlı; buradan okunamaz
    // (döngüsel bağımlılık). Önceki özet doğrudan hesaplanır.
    final before = RouteAnalysis.run(
      ref.read(routingGraphProvider),
      state.pairs,
      state.settings,
    ).summary;
    state = state.copyWith(
      profile: profile,
      settings: settings,
      previousSummary: settings == state.settings ? null : before,
    );
  }

  /// Profili seçer ve katsayılarını yükler.
  void selectProfile(CostProfile profile) =>
      _changeSettings(profile.settings, profile);

  /// Katsayı elle değişince profil "Özel" olur.
  void setCoefficient(Coefficient c, double value) =>
      _changeSettings(c.write(state.settings, value), CostProfile.custom);

  void setAvoidStairs(bool value) => _changeSettings(
    state.settings.copyWith(avoidStairs: value),
    CostProfile.custom,
  );

  /// Çifti ekler; eklenemezse kullanıcıya gösterilecek nedeni döner.
  String? addPair(String startId, String targetId) {
    if (startId == targetId) return 'Başlangıç ve hedef aynı olamaz.';
    if (state.pairs.contains((startId, targetId))) {
      return 'Bu çift zaten listede.';
    }
    state = state.copyWith(pairs: [...state.pairs, (startId, targetId)]);
    return null;
  }

  /// [startId]'den diğer tüm noktalara olan çiftleri ekler; eklenen sayıyı
  /// döner.
  int addAllFrom(String startId) {
    final graph = ref.read(routingGraphProvider);
    final added = [
      for (final id in graph.nodes.keys)
        if (id != startId && !state.pairs.contains((startId, id)))
          (startId, id),
    ];
    state = state.copyWith(pairs: [...state.pairs, ...added]);
    return added.length;
  }

  void removePair(int index) {
    final pairs = [...state.pairs]..removeAt(index);
    final selected = state.breakdownPair;
    state = state.copyWith(
      pairs: pairs,
      breakdownPair: selected >= pairs.length
          ? (pairs.isEmpty ? 0 : pairs.length - 1)
          : (index < selected ? selected - 1 : selected),
    );
  }

  void showBreakdown({int? pair, RouteKind? kind}) =>
      state = state.copyWith(breakdownPair: pair, breakdownKind: kind);
}

final analyticsControllerProvider =
    NotifierProvider.autoDispose<AnalyticsController, AnalyticsState>(
      AnalyticsController.new,
    );

/// Seçili çiftler ve katsayılarla iki algoritmanın toplu sonucu. Graf,
/// yöneticinin onayladığı engellerle kapatılmış yolları da içerir.
final routeAnalysisProvider = Provider.autoDispose<RouteAnalysis>((ref) {
  final s = ref.watch(analyticsControllerProvider);
  final graph = ref.watch(routingGraphProvider);
  return RouteAnalysis.run(graph, s.pairs, s.settings);
});
