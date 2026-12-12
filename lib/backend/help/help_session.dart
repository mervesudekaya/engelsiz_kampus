import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/campus_graph_provider.dart';
import '../../core/services/announcer.dart';
import '../../core/services/service_providers.dart';
import '../../guidance/haptic_service.dart';
import '../../location/location_service.dart';
import '../backend_providers.dart';
import '../models/help_request.dart';
import 'approximate_area.dart';

/// Talep sahibinin ekranda göreceği ve duyacağı durum cümlesi.
///
/// Bilerek "gönüllü yolda" gibi bir şey SÖYLENMEZ: uygulama gönüllünün
/// gerçekten yola çıkıp çıkmadığını bilmez.
String helpStatusMessage(HelpStatus status) => switch (status) {
  HelpStatus.open =>
    'Gönüllü aranıyor. Talebiniz müsait gönüllülere iletildi; henüz '
        'kabul eden olmadı.',
  HelpStatus.accepted =>
    'Bir gönüllü talebinizi kabul etti. Konumunuz '
        'yardım süresince yalnızca bu gönüllüyle paylaşılıyor.',
  HelpStatus.completed => 'Yardım tamamlandı. Konum paylaşımı durduruldu.',
  HelpStatus.cancelled =>
    'Yardım talebi iptal edildi. Konum paylaşımı durduruldu.',
  HelpStatus.expired =>
    'Şu anda talebinizi kabul eden gönüllü olmadı. '
        'Yeniden deneyebilir ya da çevrenizdekilerden veya kampüs '
        'güvenliğinden yardım isteyebilirsiniz.',
};

/// Talebin güncel durumu, kabul edildiyse gönüllünün adı ve tahmini
/// süresiyle: "Ayşe yardım talebinizi kabul etti, yaklaşık 3 dakikada
/// yanınızda." Ad ya da süre bilinmiyorsa uydurulmaz, söylenmez.
String helpStatusSentence(HelpRequest request) {
  if (request.status != HelpStatus.accepted) {
    return helpStatusMessage(request.status);
  }
  final who = request.volunteerName ?? 'Bir gönüllü';
  final eta = request.etaMinutes;
  final first = eta == null
      ? '$who yardım talebinizi kabul etti.'
      : '$who yardım talebinizi kabul etti, yaklaşık $eta dakikada '
            'yanınızda.';
  return '$first Konumunuz yalnızca bu gönüllüyle paylaşılıyor.';
}

/// Talep göndermeden önce gösterilen onay metni.
const helpConsentText =
    'Talebiniz kabul edilirse konumunuz yalnızca '
    'eşleştiğiniz gönüllüyle, yardım süresince paylaşılır.';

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
class HelpSession extends Notifier<HelpSessionState> {
  /// Bu sürede kimse kabul etmezse talep "süresi doldu" olur.
  static Duration noVolunteerTimeout = const Duration(minutes: 10);

  /// Kesin konum en fazla bu sıklıkta güncellenir.
  static const shareInterval = Duration(seconds: 15);

  StreamSubscription<HelpRequest?>? _requestSub;
  StreamSubscription<LocationFix>? _fixSub;
  Timer? _expireTimer;
  DateTime? _lastShared;

  @override
  HelpSessionState build() {
    ref.onDispose(_stopAll);
    return const HelpSessionState();
  }

  void _say(String text, {HapticPattern? haptic}) {
    // Ekran okuyucu açıksa o okur, değilse TTS (ikisi aynı anda konuşmaz).
    ref.read(announcerProvider).say(text);
    if (haptic != null) ref.read(hapticServiceProvider).play(haptic);
  }

  Future<void> start(HelpType type, {String? note}) async {
    final user = await ref.read(authServiceProvider).ensureSignedIn();
    if (user == null) {
      throw StateError('Oturum açılamadı. İnternet bağlantısını kontrol edin.');
    }
    final location = ref.read(locationServiceProvider);
    LocationFix? fix;
    if ((await location.ensureAvailable()).isAvailable) {
      fix = await location.currentFix(timeout: const Duration(seconds: 10));
    }
    final graph = ref.read(campusGraphProvider).requireValue;
    final area = approximateArea(graph, fix?.point);
    final help = ref.read(helpServiceProvider);
    final request = HelpRequest(
      id: help.newId(),
      requesterUid: user.uid,
      type: type,
      note: note == null || note.trim().isEmpty ? null : note.trim(),
      status: HelpStatus.open,
      areaLabel: area.label,
      approxLatitude: area.latitude,
      approxLongitude: area.longitude,
      createdAt: DateTime.now(),
    );
    await help.create(request);
    state = HelpSessionState(
      request: request,
      note: fix == null
          ? 'Konumunuz alınamadı; gönüllüler bölgenizi göremeyecek. Notta '
                'nerede olduğunuzu yazabilirsiniz.'
          : null,
    );
    _say(helpStatusMessage(HelpStatus.open), haptic: HapticPattern.general);

    _requestSub = help.watch(request.id).listen(_onUpdate);
    _expireTimer = Timer(noVolunteerTimeout, _expireIfStillOpen);
  }

  void _onUpdate(HelpRequest? request) {
    if (request == null) return;
    final previous = state.request?.status;
    state = HelpSessionState(
      request: request,
      sharingLocation: state.sharingLocation,
      note: state.note,
    );
    if (previous != request.status && request.status != HelpStatus.open) {
      _say(
        helpStatusSentence(request),
        haptic: request.status == HelpStatus.accepted
            ? HapticPattern.turn
            : HapticPattern.general,
      );
    }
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

  void _stopSharing() {
    _fixSub?.cancel();
    _fixSub = null;
    _expireTimer?.cancel();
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
  }
}

final helpSessionProvider = NotifierProvider<HelpSession, HelpSessionState>(
  HelpSession.new,
);
