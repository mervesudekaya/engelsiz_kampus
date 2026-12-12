import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/support_config.dart';
import '../../location/geo_utils.dart';
import '../models/help_request.dart';

/// Kademeli destek ayarları. Varsayılanlar [SupportConfig]'ten gelir;
/// testler [helpEscalationConfigProvider]'ı kısa sürelerle değiştirir.
class HelpEscalationConfig {
  /// İlk aşamada talebin sorulduğu en yakın gönüllü sayısı.
  final int nearbyCount;
  final Duration nearbyStageDuration;
  final Duration allStageDuration;

  /// Talep açıldıktan bu kadar sonra hâlâ kabul yoksa "süresi doldu".
  final Duration requestTimeout;

  const HelpEscalationConfig({
    this.nearbyCount = SupportConfig.nearbyVolunteerCount,
    this.nearbyStageDuration = SupportConfig.nearbyStageDuration,
    this.allStageDuration = SupportConfig.allStageDuration,
    this.requestTimeout = SupportConfig.requestTimeout,
  });
}

final helpEscalationConfigProvider = Provider<HelpEscalationConfig>(
  (ref) => const HelpEscalationConfig(),
);

/// Gönüllünün müsaitlik belgesine yazılan konum ~50 metreye yuvarlanır
/// (kesin konum paylaşılmaz).
const presenceGridDegrees = 0.0005;

double roundForPresence(double value) => double.parse(
  ((value / presenceGridDegrees).roundToDouble() * presenceGridDegrees)
      .toStringAsFixed(4),
);

/// Müsait gönüllüleri talebin yaklaşık konumuna uzaklığa göre sıralar.
/// Konumu bilinmeyen gönüllüler (ya da talebin konumu yoksa hepsi) sona,
/// uid sırasıyla eklenir. [exclude] (talep sahibi, reddedenler, zaten
/// sorulanlar) atlanır.
List<String> rankVolunteers(
  List<VolunteerPresence> volunteers, {
  double? latitude,
  double? longitude,
  Set<String> exclude = const {},
}) {
  final candidates = [
    for (final v in volunteers)
      if (!exclude.contains(v.uid)) v,
  ];
  double distance(VolunteerPresence v) {
    final lat = v.approxLatitude, lon = v.approxLongitude;
    if (latitude == null || longitude == null || lat == null || lon == null) {
      return double.infinity;
    }
    return haversineDistance(GeoPoint(latitude, longitude), GeoPoint(lat, lon));
  }

  candidates.sort((a, b) {
    final byDistance = distance(a).compareTo(distance(b));
    return byDistance != 0 ? byDistance : a.uid.compareTo(b.uid);
  });
  return [for (final v in candidates) v.uid];
}

/// Demo modunda kabul eden simüle gönüllünün adı ve tahmini varış süresi
/// (duyurularda "Demo:" ön eki ile okunur).
const demoVolunteerName = 'Ayşe';
const demoVolunteerEtaMinutes = 3;

/// Demo: talebin şu an sorulduğu (kabul edebilecek) bir demo gönüllü:
/// yakın aşamasında sorulanlardan biri, sonra demo gönüllü hesabı ya da
/// simüle gönüllüler.
String? demoVolunteerFor(
  HelpRequest request, {
  required String demoVolunteerUid,
  required List<VolunteerPresence> simulated,
}) {
  final candidates = request.stage == HelpStage.nearby
      ? request.pendingTargets
      : [demoVolunteerUid, for (final v in simulated) v.uid];
  for (final uid in candidates) {
    if (request.isOfferedTo(uid)) return uid;
  }
  return null;
}

/// Aşama değişince talep sahibine söylenecek cümle. Gerçek modda da
/// birime bildirim simüle ediliyorsa ([staffIsDemo]) bu açıkça söylenir.
String helpStageAnnouncement(
  HelpStage stage, {
  bool demo = false,
  bool staffIsDemo = SupportConfig.disabilityUnitIsDemo,
  bool noVolunteers = false,
}) {
  const unit = SupportConfig.disabilityUnitName;
  final prefix = demo ? 'Demo: ' : '';
  final simulated = demo ? ' Gerçek bir gönüllüye gönderilmedi.' : '';
  return switch (stage) {
    HelpStage.nearby =>
      '${prefix}Yakındaki gönüllülere soruyoruz. Henüz kabul eden '
          'olmadı.$simulated',
    HelpStage.all =>
      noVolunteers
          ? '${prefix}Yakında müsait gönüllü yok, tüm gönüllülere '
                'soruyoruz.$simulated'
          : '${prefix}Yakındaki gönüllülere sorduk, şimdi tüm gönüllülere '
                'soruyoruz.$simulated',
    HelpStage.staff =>
      '$prefix${noVolunteers ? 'Şu an müsait gönüllü yok.' : 'Gönüllülerden yanıt gelmedi.'} '
          '${staffIsDemo ? 'Demo: $unit\'ne haber verilmesi simüle edildi; gerçek bir bildirim gitmedi.' : '$unit\'ne haber verdik.'} '
          'Acil bir durumdaysan Güvenliği Ara düğmesini kullan.',
  };
}

/// Bir gönüllü "Şu an müsait değilim" deyince.
String helpNextVolunteerAnnouncement({bool demo = false}) =>
    '${demo ? 'Demo: ' : ''}Bir gönüllü şu an müsait değil, sıradaki '
    'gönüllüye soruyoruz.';

/// Durum ekranındaki kısa aşama satırı.
String helpStageLine(HelpStage stage, {bool demo = false}) {
  final prefix = demo ? 'Demo: ' : '';
  return switch (stage) {
    HelpStage.nearby => '${prefix}Yakındaki gönüllülere soruluyor.',
    HelpStage.all => '${prefix}Tüm müsait gönüllülere soruluyor.',
    HelpStage.staff =>
      '$prefix${SupportConfig.disabilityUnitName}\'ne haber verildi'
          '${SupportConfig.disabilityUnitIsDemo ? ' (Demo: simülasyon)' : ''}. '
          'Gönüllüler de görmeye devam ediyor.',
  };
}
