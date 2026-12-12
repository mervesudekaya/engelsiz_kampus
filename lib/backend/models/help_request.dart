import 'firestore_values.dart';

/// Yardım türleri. Öğrencinin seçtiği dört tür [studentChoices]'tır;
/// [other] eski talepler için durur.
enum HelpType {
  lost('Kayboldum'),
  obstacle('Engelle karşılaştım'),
  findEntrance('Bina girişini bulamıyorum'),
  guidance('Bana eşlik edilsin'),
  other('Diğer');

  /// "Ne tür yardım istiyorsunuz?" ekranındaki sıra.
  static const studentChoices = [lost, obstacle, findEntrance, guidance];

  final String label;

  const HelpType(this.label);
}

enum HelpStatus {
  /// Gönüllüler görebilir; henüz kimse kabul etmedi.
  open,

  /// Bir gönüllü kabul etti; kesin konum yalnızca ona açılır.
  accepted,
  completed,
  cancelled,

  /// Belirli sürede kabul eden gönüllü olmadı.
  expired;

  bool get isFinished =>
      this == completed || this == cancelled || this == expired;
}

/// Kademeli destek aşaması.
enum HelpStage {
  /// En yakın 2-3 müsait gönüllüye ([HelpRequest.targetUids]) soruluyor.
  nearby,

  /// Tüm müsait gönüllülere soruluyor.
  all,

  /// Gönüllülerden yanıt gelmedi; sorumlu birime haber verildi. Talep
  /// gönüllülere açık kalmaya devam eder.
  staff,
}

/// help_requests/{id}. Gönüllülerin görebildiği bu belgede KESİN KONUM
/// YOKTUR; yalnızca yaklaşık bölge vardır. Kesin konum help_locations'ta,
/// yalnızca talep sahibi ve kabul eden gönüllünün okuyabileceği yerdedir.
class HelpRequest {
  final String id;
  final String requesterUid;
  final HelpType type;
  final String? note;
  final HelpStatus status;

  /// Yaklaşık bölge, ör. "Merkez Meydan civarı".
  final String areaLabel;

  /// ~200 metrelik ızgaraya yuvarlanmış konum (kesin konum değil).
  final double? approxLatitude;
  final double? approxLongitude;

  final DateTime createdAt;
  final String? acceptedBy;
  final DateTime? acceptedAt;
  final DateTime? closedAt;

  /// Kabul eden gönüllünün yalnızca adı (ör. "Ayşe"); talep sahibine
  /// "Ayşe yardım talebinizi kabul etti" demek için. Soyadı yazılmaz.
  final String? volunteerName;

  /// Gönüllünün kabul ederken kendi konumundan hesaplanan yaklaşık
  /// yürüme süresi (dakika). Gönüllünün konumu yoksa null.
  final int? etaMinutes;

  /// Kademeli destek aşaması.
  final HelpStage stage;

  /// [HelpStage.nearby] aşamasında talebin sorulduğu gönüllüler (sıradaki
  /// gönüllü eklendikçe büyür). Yalnızca bunlar görür ve kabul edebilir.
  final List<String> targetUids;

  /// "Şu an müsait değilim" diyen gönüllüler; talep onlara bir daha
  /// gösterilmez.
  final List<String> declinedBy;

  /// Şu anki aşamanın başladığı an.
  final DateTime? stageStartedAt;

  /// Sorumlu birime haber verildiği an.
  final DateTime? staffNotifiedAt;

  /// Kabul eden gönüllü yola çıktı (kabul ettiği yerden uzaklaştı).
  final DateTime? departedAt;

  /// Kabul eden gönüllü "Öğrencinin yanına vardım" dedi.
  final DateTime? arrivedAt;

  /// Birime düşen talebi Engelli Öğrenci Birimi personeli "İlgileniyorum"
  /// diyerek üstlendi ([acceptedBy] personelin uid'i).
  final bool claimedByStaff;

  const HelpRequest({
    required this.id,
    required this.requesterUid,
    required this.type,
    required this.status,
    required this.areaLabel,
    required this.createdAt,
    this.note,
    this.approxLatitude,
    this.approxLongitude,
    this.acceptedBy,
    this.acceptedAt,
    this.closedAt,
    this.volunteerName,
    this.etaMinutes,
    this.stage = HelpStage.all,
    this.targetUids = const [],
    this.declinedBy = const [],
    this.stageStartedAt,
    this.staffNotifiedAt,
    this.departedAt,
    this.arrivedAt,
    this.claimedByStaff = false,
  });

  /// Bu gönüllü talebi görebilir ve kabul edebilir mi? (Kurallardaki
  /// koşulun aynısı: açık, kendi talebi değil, reddetmemiş; yakın
  /// aşamasında yalnızca sorulan gönüllüler.)
  bool isOfferedTo(String volunteerUid) =>
      status == HelpStatus.open &&
      requesterUid != volunteerUid &&
      !declinedBy.contains(volunteerUid) &&
      (stage != HelpStage.nearby || targetUids.contains(volunteerUid));

  /// Yakın aşamasında hâlâ yanıt beklenen (reddetmemiş) gönüllüler.
  List<String> get pendingTargets => [
    for (final uid in targetUids)
      if (!declinedBy.contains(uid)) uid,
  ];

  Map<String, Object?> toFirestore() => {
    'requesterUid': requesterUid,
    'type': type.name,
    'note': note,
    'status': status.name,
    'areaLabel': areaLabel,
    'approxLatitude': approxLatitude,
    'approxLongitude': approxLongitude,
    'createdAt': createdAt,
    'acceptedBy': acceptedBy,
    if (acceptedAt != null) 'acceptedAt': acceptedAt,
    if (closedAt != null) 'closedAt': closedAt,
    if (volunteerName != null) 'volunteerName': volunteerName,
    if (etaMinutes != null) 'etaMinutes': etaMinutes,
    'stage': stage.name,
    'targetUids': targetUids,
    'declinedBy': declinedBy,
    if (stageStartedAt != null) 'stageStartedAt': stageStartedAt,
    if (staffNotifiedAt != null) 'staffNotifiedAt': staffNotifiedAt,
    if (departedAt != null) 'departedAt': departedAt,
    if (arrivedAt != null) 'arrivedAt': arrivedAt,
    if (claimedByStaff) 'claimedByStaff': true,
  };

  factory HelpRequest.fromFirestore(String id, Map<String, Object?> d) =>
      HelpRequest(
        id: id,
        requesterUid: d['requesterUid'] as String? ?? '',
        type: parseEnum(HelpType.values, d['type'], HelpType.other),
        note: d['note'] as String?,
        status: parseEnum(HelpStatus.values, d['status'], HelpStatus.open),
        areaLabel: d['areaLabel'] as String? ?? 'Konum bilinmiyor',
        approxLatitude: parseDouble(d['approxLatitude']),
        approxLongitude: parseDouble(d['approxLongitude']),
        createdAt: parseDate(d['createdAt']) ?? DateTime(2000),
        acceptedBy: d['acceptedBy'] as String?,
        acceptedAt: parseDate(d['acceptedAt']),
        closedAt: parseDate(d['closedAt']),
        volunteerName: d['volunteerName'] as String?,
        etaMinutes: (d['etaMinutes'] as num?)?.round(),
        // Eski belgelerde aşama yok: herkese açık sayılır.
        stage: parseEnum(HelpStage.values, d['stage'], HelpStage.all),
        targetUids: _strings(d['targetUids']),
        declinedBy: _strings(d['declinedBy']),
        stageStartedAt: parseDate(d['stageStartedAt']),
        staffNotifiedAt: parseDate(d['staffNotifiedAt']),
        departedAt: parseDate(d['departedAt']),
        arrivedAt: parseDate(d['arrivedAt']),
        claimedByStaff: d['claimedByStaff'] == true,
      );

  static List<String> _strings(Object? value) => value is List
      ? [
          for (final v in value)
            if (v is String) v,
        ]
      : const [];

  HelpRequest copyWith({
    HelpStatus? status,
    String? acceptedBy,
    DateTime? acceptedAt,
    DateTime? closedAt,
    String? volunteerName,
    int? etaMinutes,
    HelpStage? stage,
    List<String>? targetUids,
    List<String>? declinedBy,
    DateTime? stageStartedAt,
    DateTime? staffNotifiedAt,
    DateTime? departedAt,
    DateTime? arrivedAt,
    bool? claimedByStaff,
  }) => HelpRequest(
    id: id,
    requesterUid: requesterUid,
    type: type,
    note: note,
    status: status ?? this.status,
    areaLabel: areaLabel,
    approxLatitude: approxLatitude,
    approxLongitude: approxLongitude,
    createdAt: createdAt,
    acceptedBy: acceptedBy ?? this.acceptedBy,
    acceptedAt: acceptedAt ?? this.acceptedAt,
    closedAt: closedAt ?? this.closedAt,
    volunteerName: volunteerName ?? this.volunteerName,
    etaMinutes: etaMinutes ?? this.etaMinutes,
    stage: stage ?? this.stage,
    targetUids: targetUids ?? this.targetUids,
    declinedBy: declinedBy ?? this.declinedBy,
    stageStartedAt: stageStartedAt ?? this.stageStartedAt,
    staffNotifiedAt: staffNotifiedAt ?? this.staffNotifiedAt,
    departedAt: departedAt ?? this.departedAt,
    arrivedAt: arrivedAt ?? this.arrivedAt,
    claimedByStaff: claimedByStaff ?? this.claimedByStaff,
  );

  /// Gönüllü talebi bıraktı: talep yeniden açık, gönüllüye ait her bilgi
  /// (ad, süre, yola çıkma / varış) silinir; bırakan gönüllüye bir daha
  /// sorulmaz.
  HelpRequest released(String volunteerUid) => HelpRequest(
    id: id,
    requesterUid: requesterUid,
    type: type,
    note: note,
    status: HelpStatus.open,
    areaLabel: areaLabel,
    approxLatitude: approxLatitude,
    approxLongitude: approxLongitude,
    createdAt: createdAt,
    stage: stage,
    targetUids: targetUids,
    declinedBy: [...declinedBy, volunteerUid],
    stageStartedAt: stageStartedAt,
    staffNotifiedAt: staffNotifiedAt,
  );
}

/// volunteer_presence/{uid}: müsait gönüllü ve yaklaşık (~50 m'ye
/// yuvarlanmış) konumu. Ad, iletişim bilgisi ya da kesin konum YOKTUR.
/// Kademeli destekte en yakın gönüllüleri seçmek için kullanılır.
class VolunteerPresence {
  final String uid;
  final double? approxLatitude;
  final double? approxLongitude;

  const VolunteerPresence({
    required this.uid,
    this.approxLatitude,
    this.approxLongitude,
  });
}

/// help_locations/{requestId}: talep sahibinin kesin konumu. Yalnızca
/// talep kabul edildikten sonra yazılır; yardım bitince veya iptalde silinir.
class HelpLocation {
  final String requestId;
  final String requesterUid;
  final String volunteerUid;
  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime updatedAt;

  const HelpLocation({
    required this.requestId,
    required this.requesterUid,
    required this.volunteerUid,
    required this.latitude,
    required this.longitude,
    required this.updatedAt,
    this.accuracyMeters,
  });

  Map<String, Object?> toFirestore() => {
    'requesterUid': requesterUid,
    'volunteerUid': volunteerUid,
    'latitude': latitude,
    'longitude': longitude,
    'accuracyMeters': accuracyMeters,
    'updatedAt': updatedAt,
  };

  factory HelpLocation.fromFirestore(String id, Map<String, Object?> d) =>
      HelpLocation(
        requestId: id,
        requesterUid: d['requesterUid'] as String? ?? '',
        volunteerUid: d['volunteerUid'] as String? ?? '',
        latitude: parseDouble(d['latitude']) ?? 0,
        longitude: parseDouble(d['longitude']) ?? 0,
        accuracyMeters: parseDouble(d['accuracyMeters']),
        updatedAt: parseDate(d['updatedAt']) ?? DateTime(2000),
      );
}
