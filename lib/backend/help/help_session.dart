import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/campus_graph_provider.dart';
import '../../core/services/announcer.dart';
import '../../core/services/service_providers.dart';
import '../../guidance/haptic_service.dart';
import '../../location/location_service.dart';
import '../auth/access_policy.dart';
import '../backend_mode.dart';
import '../backend_providers.dart';
import '../models/help_request.dart';
import 'approximate_area.dart';
import 'help_escalation.dart';
import 'staff_notifier.dart';

/// Talep sahibinin ekranda göreceği ve duyacağı durum cümlesi.
///
/// Bilerek "gönüllü yolda" gibi bir şey SÖYLENMEZ: uygulama gönüllünün
/// gerçekten yola çıkıp çıkmadığını bilmez. Demo modunda talep kimseye
/// gitmez; bu yüzden gerçek işlem izlenimi veren cümleler yerine
/// simülasyon olduğu açıkça söylenir.
String helpStatusMessage(HelpStatus status, {bool demo = false}) =>
    demo ? _demoHelpStatusMessage(status) : _realHelpStatusMessage(status);

String _realHelpStatusMessage(HelpStatus status) => switch (status) {
  HelpStatus.open =>
    'Gönüllü aranıyor. Talebin müsait gönüllülere iletildi; henüz '
        'kabul eden olmadı.',
  HelpStatus.accepted =>
    'Bir gönüllü talebini kabul etti. Konumun '
        'yardım süresince yalnızca bu gönüllüyle paylaşılıyor.',
  HelpStatus.completed => 'Yardım tamamlandı. Konum paylaşımı durduruldu.',
  HelpStatus.cancelled =>
    'Yardım talebi iptal edildi. Konum paylaşımı durduruldu.',
  HelpStatus.expired =>
    'Şu anda talebini kabul eden gönüllü olmadı. '
        'Yeniden deneyebilir ya da çevrendekilerden veya kampüs '
        'güvenliğinden yardım isteyebilirsin.',
};

String _demoHelpStatusMessage(HelpStatus status) => switch (status) {
  HelpStatus.open =>
    'Demo: talep simüle edildi. Gerçek bir gönüllüye gönderilmedi.',
  HelpStatus.accepted =>
    'Demo: gönüllü kabulü simüle edildi. Gerçekte kimse gelmiyor; '
        'konumun kimseyle paylaşılmıyor.',
  HelpStatus.completed => 'Demo: simüle edilen yardım tamamlandı.',
  HelpStatus.cancelled => 'Demo: simüle edilen talep iptal edildi.',
  HelpStatus.expired =>
    'Demo: simüle edilen talebi kabul eden olmadı. Gerçek yardım için '
        'çevrendekilerden veya kampüs güvenliğinden yardım iste.',
};

/// Talebin güncel durumu, kabul edildiyse gönüllünün adı ve tahmini
/// süresiyle: "Ayşe yardım talebini kabul etti, yaklaşık 3 dakikada
/// yanında." Ad ya da süre bilinmiyorsa uydurulmaz, söylenmez. Demo
/// modunda ad ve süre söylenmez.
String helpStatusSentence(HelpRequest request, {bool demo = false}) {
  if (request.status != HelpStatus.accepted) {
    return helpStatusMessage(request.status, demo: demo);
  }
  final progress = request.arrivedAt != null || request.departedAt != null
      ? helpProgressAnnouncement(request, demo: demo)
      : helpAcceptedAnnouncement(request, demo: demo);
  return demo
      ? progress
      : '$progress Konumun yalnızca bu gönüllüyle paylaşılıyor.';
}

/// Demo duyurularının sonuna eklenir: gerçek işlem izlenimi verilmez.
const _demoSuffix = ' Bu bir simülasyon; gerçekte kimse gelmiyor.';

/// "Ayşe yardım talebini kabul etti, yaklaşık 3 dakikada yanında."
/// Ad ya da süre bilinmiyorsa uydurulmaz.
String helpAcceptedAnnouncement(HelpRequest request, {bool demo = false}) {
  final who = request.volunteerName ?? 'Bir gönüllü';
  final eta = request.etaMinutes;
  final text = eta == null
      ? '$who yardım talebini kabul etti.'
      : '$who yardım talebini kabul etti, yaklaşık $eta dakikada yanında.';
  return demo ? 'Demo: $text$_demoSuffix' : text;
}

/// "Gönüllü yola çıktı" / "Gönüllü yanına vardı".
String helpProgressAnnouncement(HelpRequest request, {bool demo = false}) {
  final who = request.volunteerName ?? 'Gönüllü';
  final eta = request.etaMinutes;
  final text = request.arrivedAt != null
      ? '$who yanına vardı.'
      : eta == null
      ? '$who yola çıktı.'
      : '$who yola çıktı, yaklaşık $eta dakikada yanında.';
  return demo ? 'Demo: $text$_demoSuffix' : text;
}

/// Kabul eden gönüllü talebi bıraktı.
String helpReleasedAnnouncement({bool demo = false}) =>
    '${demo ? 'Demo: ' : ''}Gönüllü talebi bırakmak zorunda kaldı. '
    'Konumun artık onunla paylaşılmıyor. Talebin yeniden gönüllülere '
    'soruluyor.';

/// Talep göndermeden önce gösterilen onay metni.
const helpConsentText =
    'Talebin kabul edilirse konumun yalnızca '
    'eşleştiğin gönüllüyle, yardım süresince paylaşılır.';

class HelpSessionState {
  final HelpRequest? request;
  final bool sharingLocation;

  /// Konum alınamadıysa vb. ek açıklama.
  final String? note;

  const HelpSessionState({
    this.request,
    this.sharingLocation = false,
    this.note,
  });

  bool get isActive => request != null && !request!.status.isFinished;
}

/// Talep sahibinin tarafı: talebi oluşturur, durumunu izler; talep kabul
/// edilince kesin konumu YALNIZCA kabul eden gönüllüyle paylaşmaya başlar,
/// yardım bitince veya iptalde paylaşımı durdurur ve konum belgesini siler.
///
/// Kademeli destek (sunucu kodu olmadığı için talep sahibinin telefonu
/// yürütür; süreler [helpEscalationConfigProvider]'dan):
/// 1. Talep en yakın 2-3 müsait gönüllüye gider ([HelpStage.nearby]).
///    Biri "müsait değilim" derse sıradaki en yakın gönüllü eklenir;
///    sorulacak kimse kalmazsa hemen 2. aşamaya geçilir.
/// 2. Süre dolarsa tüm müsait gönüllülere gider ([HelpStage.all]).
///    Hepsi "müsait değilim" derse hemen 3. aşamaya geçilir.
/// 3. Süre dolarsa sorumlu birime haber verilir ([HelpStage.staff]);
///    talep gönüllülere açık kalır.
/// Her aşama talep sahibine sesli söylenir.
class HelpSession extends Notifier<HelpSessionState> {
  /// Kesin konum en fazla bu sıklıkta güncellenir.
  static const shareInterval = Duration(seconds: 15);

  StreamSubscription<HelpRequest?>? _requestSub;
  StreamSubscription<LocationFix>? _fixSub;
  Timer? _expireTimer;
  Timer? _stageTimer;
  DateTime? _lastShared;

  /// En yakın gönüllüler bu noktaya göre sıralanır (yalnızca bu telefonda
  /// tutulur, hiçbir yere yazılmaz).
  double? _rankLatitude;
  double? _rankLongitude;

  /// Bir sonraki aşama duyurusu "müsait gönüllü yok" diye mi başlasın?
  bool _noVolunteersNote = false;

  /// Talep bırakılınca "yeniden soruluyor" zaten söylendi: yakın aşamasına
  /// dönüşte ayrıca "Yakındaki gönüllülere soruyoruz" denmez.
  bool _quietNearbyAnnouncement = false;

  /// Aşama değişiklikleri sırayla yapılır (aynı anda iki güncelleme olmaz).
  Future<void> _escalation = Future.value();

  HelpEscalationConfig get _config => ref.read(helpEscalationConfigProvider);

  @override
  HelpSessionState build() {
    ref.onDispose(_stopAll);
    return const HelpSessionState();
  }

  bool get _demo => ref.read(backendModeProvider).isDemo;

  void _say(String text, {HapticPattern? haptic}) {
    // Ekran okuyucu açıksa o okur, değilse TTS (ikisi aynı anda konuşmaz).
    ref.read(announcerProvider).say(text);
    if (haptic != null) ref.read(hapticServiceProvider).play(haptic);
  }

  Future<void> start(HelpType type, {String? note}) async {
    final user = await ref.read(authServiceProvider).ensureSignedIn();
    if (user == null) {
      throw StateError('Oturum açılamadı. İnternet bağlantını kontrol et.');
    }
    if (!canRequestHelp(user)) {
      throw StateError('Yardım istemek için öğrenci mailinle giriş yap.');
    }
    final location = ref.read(locationServiceProvider);
    LocationFix? fix;
    if ((await location.ensureAvailable()).isAvailable) {
      fix = await location.currentFix(timeout: const Duration(seconds: 10));
    }
    final graph = ref.read(campusGraphProvider).requireValue;
    final area = approximateArea(graph, fix?.point);
    final help = ref.read(helpServiceProvider);
    _rankLatitude = fix?.point.latitude ?? area.latitude;
    _rankLongitude = fix?.point.longitude ?? area.longitude;
    final nearest = await _rank(exclude: {user.uid});
    final targets = nearest.take(_config.nearbyCount).toList();
    final now = DateTime.now();
    var request = HelpRequest(
      id: help.newId(),
      requesterUid: user.uid,
      type: type,
      note: note == null || note.trim().isEmpty ? null : note.trim(),
      status: HelpStatus.open,
      areaLabel: area.label,
      approxLatitude: area.latitude,
      approxLongitude: area.longitude,
      createdAt: now,
      // Müsait gönüllü yoksa doğrudan sorumlu birime haber verilir.
      stage: targets.isEmpty ? HelpStage.staff : HelpStage.nearby,
      targetUids: targets,
      stageStartedAt: now,
      staffNotifiedAt: targets.isEmpty ? now : null,
    );
    await help.create(request);
    if (targets.isEmpty) {
      await ref.read(staffNotifierProvider).notify(request);
    }
    state = HelpSessionState(
      request: request,
      note: fix == null
          ? 'Konumun alınamadı; gönüllüler bölgeni göremeyecek. Notta '
                'nerede olduğunu yazabilirsin.'
          : null,
    );
    _say(
      helpStageAnnouncement(
        request.stage,
        demo: _demo,
        staffIsDemo: ref.read(staffNotifierProvider).isDemo,
        noVolunteers: targets.isEmpty,
      ),
      haptic: HapticPattern.general,
    );

    _requestSub = help.watch(request.id).listen(_onUpdate);
    _expireTimer = Timer(_config.requestTimeout, _expireIfStillOpen);
    if (request.stage == HelpStage.nearby) {
      _stageTimer = Timer(_config.nearbyStageDuration, _toAllStage);
    }
  }

  /// Müsait gönüllüler, en yakından uzağa.
  Future<List<String>> _rank({Set<String> exclude = const {}}) async {
    List<VolunteerPresence> available;
    try {
      available = await ref.read(authServiceProvider).availableVolunteers();
    } catch (e) {
      debugPrint('Müsait gönüllüler okunamadı: $e');
      available = const [];
    }
    return rankVolunteers(
      available,
      latitude: _rankLatitude,
      longitude: _rankLongitude,
      exclude: exclude,
    );
  }

  void _serial(Future<void> Function() step) {
    _escalation = _escalation.then((_) => step()).catchError((Object e) {
      debugPrint('Kademeli destek adımı başarısız: $e');
    });
  }

  HelpRequest? get _openRequest {
    final request = state.request;
    return request != null && request.status == HelpStatus.open
        ? request
        : null;
  }

  void _toAllStage() => _serial(() async {
    final request = _openRequest;
    if (request == null || request.stage != HelpStage.nearby) return;
    final everyone = await _rank(
      exclude: {request.requesterUid, ...request.declinedBy},
    );
    if (everyone.isEmpty) {
      // Sorulacak kimse kalmadı: doğrudan birime.
      _noVolunteersNote = true;
      await _notifyStaff(request);
      return;
    }
    await ref
        .read(helpServiceProvider)
        .updateStage(request.id, stage: HelpStage.all);
  });

  void _toStaffStage() => _serial(() async {
    final request = _openRequest;
    if (request == null || request.stage == HelpStage.staff) return;
    await _notifyStaff(request);
  });

  Future<void> _notifyStaff(HelpRequest request) async {
    final now = DateTime.now();
    await ref.read(staffNotifierProvider).notify(request);
    await ref
        .read(helpServiceProvider)
        .updateStage(request.id, stage: HelpStage.staff, staffNotifiedAt: now);
  }

  /// Bir gönüllü "müsait değilim" dedi: talep sıradakine geçer.
  void _onDeclined(HelpRequest request) => _serial(() async {
    final current = _openRequest;
    if (current == null) return;
    switch (current.stage) {
      case HelpStage.nearby:
        final pending = current.pendingTargets;
        final missing = _config.nearbyCount - pending.length;
        final next = missing <= 0
            ? const <String>[]
            : (await _rank(
                exclude: {
                  current.requesterUid,
                  ...current.declinedBy,
                  ...current.targetUids,
                },
              )).take(missing).toList();
        if (next.isNotEmpty) {
          _say(helpNextVolunteerAnnouncement(demo: _demo));
          await ref
              .read(helpServiceProvider)
              .updateStage(
                current.id,
                stage: HelpStage.nearby,
                targetUids: [...current.targetUids, ...next],
              );
        } else if (pending.isEmpty) {
          _stageTimer?.cancel();
          _noVolunteersNote = false;
          final everyone = await _rank(
            exclude: {current.requesterUid, ...current.declinedBy},
          );
          if (everyone.isEmpty) {
            _noVolunteersNote = true;
            await _notifyStaff(current);
          } else {
            await ref
                .read(helpServiceProvider)
                .updateStage(current.id, stage: HelpStage.all);
          }
        }
      case HelpStage.all:
        final remaining = await _rank(
          exclude: {current.requesterUid, ...current.declinedBy},
        );
        if (remaining.isEmpty) {
          _stageTimer?.cancel();
          await _notifyStaff(current);
        }
      case HelpStage.staff:
        break;
    }
  });

  /// Aşama değişti: sesli bildir ve sıradaki aşamanın süresini başlat.
  void _onStageChanged(HelpRequest request) {
    _stageTimer?.cancel();
    if (request.stage == HelpStage.all) {
      _stageTimer = Timer(_config.allStageDuration, _toStaffStage);
    }
    if (request.stage == HelpStage.nearby) {
      _stageTimer = Timer(_config.nearbyStageDuration, _toAllStage);
      if (_quietNearbyAnnouncement) {
        _quietNearbyAnnouncement = false;
        return;
      }
    }
    _say(
      helpStageAnnouncement(
        request.stage,
        demo: _demo,
        staffIsDemo: ref.read(staffNotifierProvider).isDemo,
        noVolunteers: _noVolunteersNote,
      ),
      haptic: HapticPattern.general,
    );
    _noVolunteersNote = false;
  }

  void _onUpdate(HelpRequest? request) {
    if (request == null) return;
    final previousRequest = state.request;
    final previous = previousRequest?.status;
    state = HelpSessionState(
      request: request,
      sharingLocation: state.sharingLocation,
      note: state.note,
    );
    if (previous == HelpStatus.accepted && request.status == HelpStatus.open) {
      _onReleased(request);
    } else if (request.status == HelpStatus.open && previousRequest != null) {
      if (request.stage != previousRequest.stage) _onStageChanged(request);
      if (request.declinedBy.length > previousRequest.declinedBy.length) {
        _onDeclined(request);
      }
    }
    if (previous == HelpStatus.accepted &&
        request.status == HelpStatus.accepted &&
        previousRequest != null) {
      final arrived =
          previousRequest.arrivedAt == null && request.arrivedAt != null;
      final departed =
          previousRequest.departedAt == null && request.departedAt != null;
      if (arrived || departed) {
        _say(
          helpProgressAnnouncement(request, demo: _demo),
          haptic: HapticPattern.turn,
        );
      }
    }
    if (previous != request.status && request.status != HelpStatus.open) {
      _say(
        helpStatusSentence(request, demo: _demo),
        haptic: request.status == HelpStatus.accepted
            ? HapticPattern.turn
            : HapticPattern.general,
      );
    }
    if (request.status != HelpStatus.open) _stageTimer?.cancel();
    if (request.status == HelpStatus.accepted && _fixSub == null) {
      _expireTimer?.cancel();
      _startSharing(request);
    }
    if (request.status.isFinished) _stopSharing();
  }

  Future<void> _share(HelpRequest request, LocationFix fix) async {
    final volunteer = request.acceptedBy;
    if (volunteer == null) return;
    _lastShared = DateTime.now();
    try {
      await ref
          .read(helpServiceProvider)
          .shareLocation(
            HelpLocation(
              requestId: request.id,
              requesterUid: request.requesterUid,
              volunteerUid: volunteer,
              latitude: fix.point.latitude,
              longitude: fix.point.longitude,
              accuracyMeters: fix.accuracyMeters,
              updatedAt: DateTime.now(),
            ),
          );
    } catch (e) {
      debugPrint('Konum paylaşılamadı: $e');
    }
  }

  Future<void> _startSharing(HelpRequest request) async {
    final location = ref.read(locationServiceProvider);
    _fixSub = location.fixes.listen((fix) {
      final last = _lastShared;
      final current = state.request;
      if (current == null || current.status != HelpStatus.accepted) return;
      if (last == null || DateTime.now().difference(last) >= shareInterval) {
        _share(current, fix);
      }
    });
    state = HelpSessionState(
      request: state.request,
      sharingLocation: true,
      note: state.note,
    );
    final first =
        location.lastFix ??
        await location.currentFix(timeout: const Duration(seconds: 10));
    if (first != null && state.request?.status == HelpStatus.accepted) {
      await _share(state.request!, first);
    }
  }

  /// Gönüllü talebi bıraktı: konum paylaşımı hemen durur (konum belgesini
  /// servis zaten sildi), talep en yakın gönüllülerden başlayarak yeniden
  /// sıraya girer.
  void _onReleased(HelpRequest request) {
    _stopLocationSharing();
    _say(helpReleasedAnnouncement(demo: _demo), haptic: HapticPattern.general);
    _expireTimer?.cancel();
    _expireTimer = Timer(_config.requestTimeout, _expireIfStillOpen);
    _serial(() async {
      final current = _openRequest;
      if (current == null) return;
      final next = (await _rank(
        exclude: {current.requesterUid, ...current.declinedBy},
      )).take(_config.nearbyCount).toList();
      if (next.isEmpty) {
        if (current.stage == HelpStage.staff) return;
        _noVolunteersNote = true;
        await _notifyStaff(current);
        return;
      }
      _quietNearbyAnnouncement = current.stage != HelpStage.nearby;
      await ref
          .read(helpServiceProvider)
          .updateStage(current.id, stage: HelpStage.nearby, targetUids: next);
      if (current.stage == HelpStage.nearby) {
        _stageTimer?.cancel();
        _stageTimer = Timer(_config.nearbyStageDuration, _toAllStage);
      }
    });
  }

  void _stopLocationSharing() {
    _fixSub?.cancel();
    _fixSub = null;
    _lastShared = null;
    if (state.sharingLocation) {
      state = HelpSessionState(request: state.request, note: state.note);
    }
  }

  void _stopSharing() {
    _fixSub?.cancel();
    _fixSub = null;
    _expireTimer?.cancel();
    _stageTimer?.cancel();
    if (state.sharingLocation) {
      state = HelpSessionState(request: state.request, note: state.note);
    }
  }

  Future<void> _expireIfStillOpen() async {
    final request = state.request;
    if (request != null && request.status == HelpStatus.open) {
      await ref
          .read(helpServiceProvider)
          .finish(request.id, HelpStatus.expired);
    }
  }

  Future<void> cancel() => _finish(HelpStatus.cancelled);

  Future<void> complete() => _finish(HelpStatus.completed);

  Future<void> _finish(HelpStatus status) async {
    final request = state.request;
    if (request == null || request.status.isFinished) return;
    _stopSharing();
    // Konum belgesi de silinir (servis içinde, aynı toplu yazmada).
    await ref.read(helpServiceProvider).finish(request.id, status);
  }

  /// Biten talebi ekrandan kaldırır; yeni talep oluşturulabilir.
  void clear() {
    _stopAll();
    state = const HelpSessionState();
  }

  void _stopAll() {
    _requestSub?.cancel();
    _requestSub = null;
    _fixSub?.cancel();
    _fixSub = null;
    _expireTimer?.cancel();
    _stageTimer?.cancel();
  }
}

final helpSessionProvider = NotifierProvider<HelpSession, HelpSessionState>(
  HelpSession.new,
);
