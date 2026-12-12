import '../backend_providers.dart';
import '../models/help_request.dart';
import '../models/obstacle_report.dart';

/// Demo örnek kayıtlarının id öneki; yönetici panelinde "Demo örnek"
/// diye işaretlenir.
const demoSamplePrefix = 'demo-ornek-';

bool isDemoSample(String id) => id.startsWith(demoSamplePrefix);

/// Demo yönetici paneli boş görünmesin diye örnek talepler ve engel
/// bildirimleri. Yalnızca bu telefonun belleğine yazılır; hiçbiri gerçek
/// kişi ya da gerçek bildirim değildir. Birden çok çağrılırsa yeniden
/// yazmaz.
void seedDemoSamples(LocalBackend local, {DateTime? now}) {
  final t = now ?? DateTime.now();
  if (local.helpRequests['${demoSamplePrefix}t1'] != null) return;

  final requests = [
    // Birime düşen (cevapsız): gönüllülerden yanıt gelmedi.
    HelpRequest(
      id: '${demoSamplePrefix}t1',
      requesterUid: '${demoSamplePrefix}ogrenci-1',
      type: HelpType.lost,
      status: HelpStatus.open,
      areaLabel: 'Mühendislik Fakültesi yakını',
      approxLatitude: 39.9015,
      approxLongitude: 32.8606,
      createdAt: t.subtract(const Duration(minutes: 6)),
      note: 'Demo örnek talep',
      stage: HelpStage.staff,
      stageStartedAt: t.subtract(const Duration(minutes: 4)),
      staffNotifiedAt: t.subtract(const Duration(minutes: 4)),
    ),
    // Bekleyen: yakındaki gönüllülere soruluyor.
    HelpRequest(
      id: '${demoSamplePrefix}t2',
      requesterUid: '${demoSamplePrefix}ogrenci-2',
      type: HelpType.guidance,
      status: HelpStatus.open,
      areaLabel: 'Kütüphane Girişi yakını',
      approxLatitude: 39.9018,
      approxLongitude: 32.8600,
      createdAt: t.subtract(const Duration(seconds: 40)),
      note: 'Demo örnek talep',
      stage: HelpStage.nearby,
      targetUids: const ['demo-sim-2'],
      stageStartedAt: t.subtract(const Duration(seconds: 40)),
    ),
    // Kabul edilen.
    HelpRequest(
      id: '${demoSamplePrefix}t3',
      requesterUid: '${demoSamplePrefix}ogrenci-3',
      type: HelpType.findEntrance,
      status: HelpStatus.accepted,
      areaLabel: 'Merkez Meydan civarı',
      approxLatitude: 39.9012,
      approxLongitude: 32.8604,
      createdAt: t.subtract(const Duration(minutes: 9)),
      acceptedBy: 'demo-sim-1',
      acceptedAt: t.subtract(const Duration(minutes: 7)),
      volunteerName: 'Ayşe',
      etaMinutes: 3,
      departedAt: t.subtract(const Duration(minutes: 6)),
    ),
    // Tamamlananlar.
    HelpRequest(
      id: '${demoSamplePrefix}t4',
      requesterUid: '${demoSamplePrefix}ogrenci-4',
      type: HelpType.guidance,
      status: HelpStatus.completed,
      areaLabel: 'Yemekhane Girişi yakını',
      createdAt: t.subtract(const Duration(hours: 2)),
      acceptedBy: 'demo-sim-1',
      acceptedAt: t.subtract(const Duration(hours: 2)),
      closedAt: t.subtract(const Duration(hours: 1, minutes: 40)),
      volunteerName: 'Ayşe',
    ),
    HelpRequest(
      id: '${demoSamplePrefix}t5',
      requesterUid: '${demoSamplePrefix}ogrenci-5',
      type: HelpType.obstacle,
      status: HelpStatus.completed,
      areaLabel: 'Otobüs Durağı civarı',
      createdAt: t.subtract(const Duration(days: 1, hours: 3)),
      acceptedBy: 'demo-sim-3',
      acceptedAt: t.subtract(const Duration(days: 1, hours: 3)),
      closedAt: t.subtract(const Duration(days: 1, hours: 2)),
      volunteerName: 'Zeynep',
    ),
  ];
  for (final r in requests) {
    local.helpRequests.put(r.id, r);
  }

  final reports = [
    ObstacleReport(
      id: '${demoSamplePrefix}b1',
      reporterUid: '${demoSamplePrefix}ogrenci-6',
      category: ReportCategory.excavation,
      createdAt: t.subtract(const Duration(minutes: 35)),
      description: 'Rampanın önü kazılmış, geçilmiyor. (Demo örnek)',
      latitude: 39.90115,
      longitude: 32.86065,
      accuracyMeters: 8,
      edgeId: 'e04',
      edgeLabel: 'Merkez Meydan – Rampa Başı',
      distanceToEdgeMeters: 4,
    ),
    ObstacleReport(
      id: '${demoSamplePrefix}b2',
      reporterUid: '${demoSamplePrefix}ogrenci-7',
      category: ReportCategory.parkedVehicle,
      createdAt: t.subtract(const Duration(hours: 3)),
      description: 'Kaldırıma araç park edilmiş. (Demo örnek)',
      latitude: 39.90060,
      longitude: 32.86080,
      accuracyMeters: 12,
    ),
  ];
  for (final r in reports) {
    local.reports.put(r.id, r);
  }

  // Önceden onaylanmış, yolu kapatan örnek: "Kapalı güzergâhlar" kartı.
  final approvedAt = t.subtract(const Duration(days: 1));
  final closed =
      ObstacleReport(
        id: '${demoSamplePrefix}b3',
        reporterUid: '${demoSamplePrefix}ogrenci-8',
        category: ReportCategory.roadClosure,
        createdAt: approvedAt.subtract(const Duration(hours: 1)),
        description: 'Spor salonu yolu bakımda. (Demo örnek)',
        latitude: 39.9018,
        longitude: 32.86125,
        edgeId: 'e12',
        edgeLabel: 'Otopark Kavşağı – Spor Salonu Girişi',
      ).reviewed(
        status: ReportStatus.approved,
        reviewerUid: 'demo-yonetici',
        at: approvedAt,
        expiresAt: t.add(const Duration(days: 6)),
        closesEdge: true,
        note: 'Bakım bir hafta sürecek.',
        reviewerName: 'Demo yönetici',
      );
  local.reports.put(closed.id, closed);
  local.obstacles.put(
    closed.id,
    ActiveObstacle(
      id: closed.id,
      edgeId: 'e12',
      category: closed.category,
      edgeLabel: closed.edgeLabel,
      approvedBy: 'demo-yonetici',
      createdAt: approvedAt,
      expiresAt: closed.expiresAt!,
    ),
  );
}
