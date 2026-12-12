import 'firestore_values.dart';

/// Engel bildirimi kategorileri. Firestore'da [name] saklanır.
enum ReportCategory {
  roadClosure('Yol kapanması', closesEdgeByDefault: true),
  excavation('Kazı çalışması', closesEdgeByDefault: true),
  parkedVehicle('Park etmiş araç'),
  damagedSidewalk('Hasarlı kaldırım'),
  blockedTactile('Kapanmış hissedilebilir yüzey'),
  unusableRamp('Kullanılamaz rampa'),
  other('Diğer');

  final String label;

  /// Yönetici onaylarken "yol tamamen kapalı" seçeneğinin varsayılanı.
  final bool closesEdgeByDefault;

  const ReportCategory(this.label, {this.closesEdgeByDefault = false});
}

enum ReportStatus {
  /// Gönderildi, yönetici kontrolü bekliyor. Grafı ETKİLEMEZ.
  pending('Kontrol bekliyor'),
  approved('Onaylandı'),
  rejected('Reddedildi');

  final String label;

  const ReportStatus(this.label);
}

/// reports/{id} belgesi.
class ObstacleReport {
  /// İstemcide üretilir; aynı bildirim iki kez gönderilirse aynı belgeye
  /// yazılır (çevrimdışı kuyrukta tekrar denemeler çift kayıt üretmez).
  final String id;
  final String reporterUid;
  final ReportCategory category;
  final String? description;

  /// Bildirim anındaki konum (yoksa null).
  final double? latitude;
  final double? longitude;
  final double? accuracyMeters;

  /// Konuma en yakın yol parçası (konum yoksa ya da doğruluk düşükse null).
  final String? edgeId;

  /// İnsanın okuyacağı yol parçası adı, ör. "Merkez Meydan – Rampa Başı".
  final String? edgeLabel;
  final double? distanceToEdgeMeters;

  final ReportStatus status;
  final DateTime createdAt;
  final String? reviewedBy;
  final DateTime? reviewedAt;

  /// Onaylanan engelin bitiş zamanı.
  final DateTime? expiresAt;

  /// Onaylanırken "yol tamamen kapalı" seçildi mi?
  final bool? closesEdge;

  /// Personelin karar açıklaması (isteğe bağlı, kısa).
  final String? reviewNote;

  /// Kararı veren personelin adı / maili (uid [reviewedBy]'da).
  final String? reviewerName;

  const ObstacleReport({
    required this.id,
    required this.reporterUid,
    required this.category,
    required this.createdAt,
    this.description,
    this.latitude,
    this.longitude,
    this.accuracyMeters,
    this.edgeId,
    this.edgeLabel,
    this.distanceToEdgeMeters,
    this.status = ReportStatus.pending,
    this.reviewedBy,
    this.reviewedAt,
    this.expiresAt,
    this.closesEdge,
    this.reviewNote,
    this.reviewerName,
  });

  bool get hasLocation => latitude != null && longitude != null;

  /// İstemcinin oluşturduğu alanlar (firestore.rules bunları bekler).
  Map<String, Object?> toFirestore() => {
    'reporterUid': reporterUid,
    'category': category.name,
    'description': description,
    'latitude': latitude,
    'longitude': longitude,
    'accuracyMeters': accuracyMeters,
    'edgeId': edgeId,
    'edgeLabel': edgeLabel,
    'distanceToEdgeMeters': distanceToEdgeMeters,
    'status': status.name,
    'createdAt': createdAt,
    if (reviewedBy != null) 'reviewedBy': reviewedBy,
    if (reviewedAt != null) 'reviewedAt': reviewedAt,
    if (expiresAt != null) 'expiresAt': expiresAt,
    if (closesEdge != null) 'closesEdge': closesEdge,
    if (reviewNote != null) 'reviewNote': reviewNote,
    if (reviewerName != null) 'reviewerName': reviewerName,
  };

  factory ObstacleReport.fromFirestore(String id, Map<String, Object?> d) =>
      ObstacleReport(
        id: id,
        reporterUid: d['reporterUid'] as String? ?? '',
        category: parseEnum(
          ReportCategory.values,
          d['category'],
          ReportCategory.other,
        ),
        description: d['description'] as String?,
        latitude: parseDouble(d['latitude']),
        longitude: parseDouble(d['longitude']),
        accuracyMeters: parseDouble(d['accuracyMeters']),
        edgeId: d['edgeId'] as String?,
        edgeLabel: d['edgeLabel'] as String?,
        distanceToEdgeMeters: parseDouble(d['distanceToEdgeMeters']),
        status: parseEnum(
          ReportStatus.values,
          d['status'],
          ReportStatus.pending,
        ),
        createdAt: parseDate(d['createdAt']) ?? DateTime(2000),
        reviewedBy: d['reviewedBy'] as String?,
        reviewedAt: parseDate(d['reviewedAt']),
        expiresAt: parseDate(d['expiresAt']),
        closesEdge: d['closesEdge'] as bool?,
        reviewNote: d['reviewNote'] as String?,
        reviewerName: d['reviewerName'] as String?,
      );

  /// Yerel kuyruk için (shared_preferences, JSON).
  Map<String, Object?> toJson() => {'id': id, ...toJsonSafe(toFirestore())};

  factory ObstacleReport.fromJson(Map<String, Object?> json) =>
      ObstacleReport.fromFirestore(json['id'] as String, json);

  ObstacleReport reviewed({
    required ReportStatus status,
    required String reviewerUid,
    required DateTime at,
    DateTime? expiresAt,
    bool? closesEdge,
    String? note,
    String? reviewerName,
  }) => ObstacleReport(
    id: id,
    reporterUid: reporterUid,
    category: category,
    createdAt: createdAt,
    description: description,
    latitude: latitude,
    longitude: longitude,
    accuracyMeters: accuracyMeters,
    edgeId: edgeId,
    edgeLabel: edgeLabel,
    distanceToEdgeMeters: distanceToEdgeMeters,
    status: status,
    reviewedBy: reviewerUid,
    reviewedAt: at,
    expiresAt: expiresAt,
    closesEdge: closesEdge,
    reviewNote: note,
    reviewerName: reviewerName,
  );
}

/// active_obstacles/{reportId}: onaylanmış, yolu TAMAMEN kapatan engel.
/// Uygulama bunu dinler ve [edgeId] kenarını kapalı sayar.
class ActiveObstacle {
  /// Kaynak bildirimin id'si (belge id'si de odur).
  final String id;
  final String edgeId;
  final ReportCategory category;
  final String? edgeLabel;
  final String approvedBy;
  final DateTime createdAt;
  final DateTime expiresAt;

  /// Yönetici engeli erken kaldırırsa false olur.
  final bool active;

  const ActiveObstacle({
    required this.id,
    required this.edgeId,
    required this.category,
    required this.approvedBy,
    required this.createdAt,
    required this.expiresAt,
    this.edgeLabel,
    this.active = true,
  });

  /// Süresi dolan engel kendiliğinden pasiftir: belge silinmese bile
  /// [expiresAt] geçtiyse kenar yeniden açık sayılır.
  bool isActiveAt(DateTime now) => active && expiresAt.isAfter(now);

  Map<String, Object?> toFirestore() => {
    'edgeId': edgeId,
    'category': category.name,
    'edgeLabel': edgeLabel,
    'approvedBy': approvedBy,
    'createdAt': createdAt,
    'expiresAt': expiresAt,
    'active': active,
  };

  factory ActiveObstacle.fromFirestore(String id, Map<String, Object?> d) =>
      ActiveObstacle(
        id: id,
        edgeId: d['edgeId'] as String? ?? '',
        category: parseEnum(
          ReportCategory.values,
          d['category'],
          ReportCategory.other,
        ),
        edgeLabel: d['edgeLabel'] as String?,
        approvedBy: d['approvedBy'] as String? ?? '',
        createdAt: parseDate(d['createdAt']) ?? DateTime(2000),
        // Bitişi okunamayan engel kapalı kabul edilmez.
        expiresAt: parseDate(d['expiresAt']) ?? DateTime(2000),
        active: d['active'] == true,
      );
}
