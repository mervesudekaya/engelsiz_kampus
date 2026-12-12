import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/campus_graph_provider.dart';
import '../../core/services/service_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../guidance/where_am_i.dart';
import '../../location/location_service.dart';

/// Ana sayfadaki "Neredeyim?" kartının ve GPS rozetinin verisi.
class HomeLocation {
  /// Konum servisi ve izin durumu (rozet: "GPS Aktif" / "GPS Kapalı").
  final LocationAvailability availability;

  /// En yakın kayıtlı nokta ve cümle; konum alınamadıysa nearestNode null.
  final WhereAmIAnswer answer;

  /// Alınan konum (haritadaki mavi nokta ve doğruluk çemberi).
  final LocationFix? fix;

  const HomeLocation({
    required this.availability,
    required this.answer,
    this.fix,
  });

  bool get gpsActive => availability.isAvailable;

  /// Kartta gösterilen kısa satır, ör. "Ana Giriş yakını · 15 m".
  String get shortText {
    final node = answer.nearestNode;
    final distance = answer.distanceMeters;
    if (!availability.isAvailable || node == null || distance == null) {
      return 'Konum alınamadı';
    }
    if (!answer.reliable) return 'Konum kesin değil · en yakın: ${node.name}';
    if (distance > farAwayMeters) {
      return 'Kayıtlı kampüs noktalarından uzaktasınız';
    }
    final meters = distance < 8
        ? 'birkaç metre'
        : '${(distance / 5).round() * 5} m';
    return '${node.name} yakını · $meters';
  }

  /// "Sesli Dinle" ile okunan tam cümle.
  String get spokenText => availability.isAvailable
      ? answer.text
      : 'Konum alınamadı. ${availability.message}';

  static const farAwayMeters = 150.0;
}

/// Ana sayfa ve harita açıkken konumu bir kez alır; [HomeLocationController.refresh]
/// ile yenilenir. Konum izni gerekirse burada istenir.
final homeLocationProvider =
    AsyncNotifierProvider.autoDispose<HomeLocationController, HomeLocation>(
      HomeLocationController.new,
    );

class HomeLocationController extends AsyncNotifier<HomeLocation> {
  @override
  Future<HomeLocation> build() async {
    final location = ref.watch(locationServiceProvider);
    final graph = await ref.watch(campusGraphProvider.future);
    final availability = await location.ensureAvailable();
    final fix = availability.isAvailable
        ? await location.currentFix(timeout: const Duration(seconds: 10))
        : null;
    return HomeLocation(
      availability: availability,
      fix: fix,
      answer: describeWhereAmI(
        graph,
        fix,
        farAwayMeters: HomeLocation.farAwayMeters,
      ),
    );
  }

  /// Konumu yeniden alır ve sonucu döndürür.
  Future<HomeLocation> refresh() async {
    // Önceki değer yükleme sırasında da görünür kalır.
    ref.invalidateSelf();
    return future;
  }
}

/// Son rota oluşturulan hedefler (en yeni önce, en fazla [max]).
/// shared_preferences'ta saklanır; artık haritada olmayanlar gösterilmez.
final recentTargetsProvider =
    NotifierProvider<RecentTargetsController, List<String>>(
      RecentTargetsController.new,
    );

class RecentTargetsController extends Notifier<List<String>> {
  static const storageKey = 'recentTargets';
  static const max = 3;

  @override
  List<String> build() {
    final saved =
        ref.watch(sharedPreferencesProvider).getStringList(storageKey) ??
        const [];
    final graph = ref.watch(campusGraphProvider).value;
    return [
      for (final id in saved)
        if (graph == null || graph.nodes.containsKey(id)) id,
    ].take(max).toList();
  }

  Future<void> add(String targetId) async {
    final updated = [
      targetId,
      ...state.where((id) => id != targetId),
    ].take(max).toList();
    state = updated;
    await ref.read(targetVisitsProvider.notifier).add(targetId);
    await ref
        .read(sharedPreferencesProvider)
        .setStringList(storageKey, updated);
  }
}

/// Açılış (giriş) ekranı bir kez gösterilir; sonraki açılışlarda atlanır.
final onboardingDoneProvider = NotifierProvider<OnboardingController, bool>(
  OnboardingController.new,
);

class OnboardingController extends Notifier<bool> {
  static const storageKey = 'onboardingDone';

  @override
  bool build() =>
      ref.watch(sharedPreferencesProvider).getBool(storageKey) ?? false;

  Future<void> complete() async {
    state = true;
    await ref.read(sharedPreferencesProvider).setBool(storageKey, true);
  }
}

/// Her hedefe kaç kez rota oluşturulduğu (bu telefonda). Hedef listesinin
/// başındaki "En çok gidilen yerler" ve sesle aramada eşit eşleşmelerin
/// sıralaması buradan gelir. Sunucuya gönderilmez.
final targetVisitsProvider =
    NotifierProvider<TargetVisitsController, Map<String, int>>(
      TargetVisitsController.new,
    );

class TargetVisitsController extends Notifier<Map<String, int>> {
  static const storageKey = 'targetVisits';

  @override
  Map<String, int> build() {
    final saved =
        ref.watch(sharedPreferencesProvider).getStringList(storageKey) ??
        const [];
    return {
      for (final entry in saved)
        if (entry.split('=') case [final id, final count]
            when int.tryParse(count) != null)
          id: int.parse(count),
    };
  }

  Future<void> add(String targetId) async {
    final updated = {...state, targetId: (state[targetId] ?? 0) + 1};
    state = updated;
    await ref.read(sharedPreferencesProvider).setStringList(storageKey, [
      for (final MapEntry(:key, :value) in updated.entries) '$key=$value',
    ]);
  }

  /// En çok gidilen [count] hedef (çoktan aza; eşitse son gidilen önce
  /// değil, kimliğe göre sabit sıra). Haritada olmayanlar atlanır.
  List<String> top(int count, bool Function(String id) exists) {
    final entries = state.entries.where((e) => exists(e.key)).toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    return [for (final e in entries.take(count)) e.key];
  }
}
