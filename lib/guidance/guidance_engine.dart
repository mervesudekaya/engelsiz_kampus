import 'dart:async';

import 'package:flutter/foundation.dart';

import '../location/deviation_detector.dart';
import '../location/geo_utils.dart';
import '../location/location_service.dart';
import '../models/campus_graph.dart';
import '../models/campus_node.dart';
import '../routing/dijkstra.dart';
import 'haptic_service.dart';
import 'instruction_generator.dart';
import 'tts_service.dart';
import 'where_am_i.dart';

/// Navigasyonun ayarlanabilir eşikleri.
class GuidanceConfig {
  /// Sıradaki düğüme bu mesafeden yakınsa "düğüme varıldı" sayılır.
  final double arrivalThresholdMeters;

  /// Yeniden rota hesaplamaları arasındaki en kısa süre.
  final Duration rerouteMinInterval;

  /// Rotaya bundan uzak ölçüm "rota dışı" sayılır.
  final double deviationThresholdMeters;

  /// Sapma kabulü için art arda rota dışı ölçüm sayısı.
  final int deviationConsecutiveFixes;

  /// Bundan kötü GPS doğruluğunda karar verilmez.
  final double maxAccuracyMeters;

  const GuidanceConfig({
    this.arrivalThresholdMeters = 10,
    this.rerouteMinInterval = const Duration(seconds: 15),
    this.deviationThresholdMeters = 15,
    this.deviationConsecutiveFixes = 3,
    this.maxAccuracyMeters = 20,
  });
}

enum GuidanceStatus {
  notStarted,
  navigating,
  paused,
  arrived,

  /// Hedefe giden kullanılabilir yol kalmadı.
  noRoute,

  /// Kullanıcı rotayı bitirdi.
  ended,
}

/// Aktif navigasyonun beyni: konum geldikçe sıradaki düğüme yaklaşmayı
/// kontrol eder, talimatı sesli ve titreşimli verir, sapmada rotayı
/// yeniden hesaplar.
///
/// Konumun gerçek GPS'ten mi simülasyondan mı geldiğini bilmez; yalnızca
/// [LocationService] arayüzünü kullanır.
class GuidanceEngine extends ChangeNotifier {
  CampusGraph _currentGraph;
  final String targetNodeId;
  final EdgeCostFunction edgeCost;
  final LocationService location;
  final TtsService tts;
  final HapticService haptics;
  final GuidanceConfig config;
  final DateTime Function() _now;

  GuidanceEngine({
    required CampusGraph graph,
    required this.startNodeId,
    required this.targetNodeId,
    required this.edgeCost,
    required this.location,
    required this.tts,
    required this.haptics,
    this.config = const GuidanceConfig(),
    DateTime Function()? now,
  }) : _currentGraph = graph,
       _now = now ?? DateTime.now;

  final String startNodeId;

  GuidanceStatus _status = GuidanceStatus.notStarted;
  RouteResult? _route;
  List<GuidanceStep> _steps = const [];
  int _nextNodeIndex = 0;
  String _currentInstruction = '';
  String? _failureMessage;
  LocationFix? _lastFix;
  DeviationDetector? _detector;
  DeviationResult? _lastDeviation;
  bool _offRoute = false;
  bool _accuracyLow = false;
  int _routeVersion = 0;
  int _rerouteCount = 0;
  DateTime? _lastRerouteAt;
  Timer? _rerouteTimer;
  StreamSubscription<LocationFix>? _subscription;
  bool _disposed = false;

  // --- Ekranın okuduğu durum ---

  CampusGraph get graph => _currentGraph;
  GuidanceStatus get status => _status;
  RouteResult? get route => _route;
  List<GuidanceStep> get steps => _steps;

  /// Henüz varılmamış ilk düğümün rotadaki sırası.
  int get nextNodeIndex => _nextNodeIndex;

  CampusNode? get nextNode =>
      _route == null || _nextNodeIndex >= _route!.nodeIds.length
      ? null
      : _currentGraph.nodes[_route!.nodeIds[_nextNodeIndex]];

  /// Şu an uygulanması gereken (en son verilen) talimat.
  String get currentInstruction => _currentInstruction;

  /// Sıradaki düğümde yapılacak hareketin kısa hali.
  String? get nextInstruction {
    if (_status != GuidanceStatus.navigating &&
        _status != GuidanceStatus.paused) {
      return null;
    }
    if (_nextNodeIndex >= _steps.length) return null;
    final step = _steps[_nextNodeIndex];
    return step.maneuver == Maneuver.start
        ? '${step.node.name}: rotaya katılın'
        : step.shortText;
  }

  String? get failureMessage => _failureMessage;
  LocationFix? get lastFix => _lastFix;
  DeviationResult? get lastDeviation => _lastDeviation;
  bool get isOffRoute => _offRoute;
  bool get isAccuracyLow => _accuracyLow;

  /// Rota her değiştiğinde (yeniden hesaplama) artar.
  int get routeVersion => _routeVersion;
  int get rerouteCount => _rerouteCount;
  bool get reroutePending => _rerouteTimer?.isActive ?? false;

  /// Hedefe kalan yaklaşık yürüme mesafesi (metre).
  double get remainingMeters {
    final route = _route;
    if (route == null || _status == GuidanceStatus.arrived) return 0;
    if (_nextNodeIndex >= route.nodeIds.length) return 0;
    var rest = 0.0;
    for (var i = _nextNodeIndex; i < route.edges.length; i++) {
      rest += route.edges[i].lengthMeters;
    }
    final fix = _lastFix;
    final next = nextNode;
    if (fix != null && next != null) {
      return rest + haversineDistance(fix.point, next.point);
    }
    // Konum yoksa içinde bulunulan kenarın tamamı sayılır.
    return _nextNodeIndex > 0
        ? rest + route.edges[_nextNodeIndex - 1].lengthMeters
        : rest;
  }

  // --- Komutlar ---

  /// Rotayı hesaplar, ilk talimatı verir ve konumu dinlemeye başlar.
  void start() {
    if (_status != GuidanceStatus.notStarted) return;
    final route = findRoute(_currentGraph, startNodeId, targetNodeId, edgeCost);
    if (!route.found || route.nodeIds.length < 2) {
      _fail(
        route.failureMessage ??
            'Başlangıç ve hedef aynı nokta; navigasyon başlatılamadı.',
      );
      return;
    }
    _status = GuidanceStatus.navigating;
    _setRoute(route, userPoint: null);
    _lastFix = location.lastFix;

    final first = _steps.first;
    _nextNodeIndex = 1;
    _currentInstruction = first.instruction;
    final orientation = _orientationSentence(first.nextNode!);
    _say(
      [first.instruction, ?orientation].join(' '),
      SpeechPriority.turn,
      HapticPattern.general,
    );

    _subscription = location.fixes.listen(
      _onFix,
      onError: (Object e) {
        debugPrint('Konum akışı hatası: $e');
      },
    );
    notifyListeners();
  }

  void pause() {
    if (_status != GuidanceStatus.navigating) return;
    _status = GuidanceStatus.paused;
    _rerouteTimer?.cancel();
    tts.stopAll();
    tts.speak(
      'Navigasyon duraklatıldı.',
      priority: SpeechPriority.info,
      force: true,
    );
    notifyListeners();
  }

  void resume() {
    if (_status != GuidanceStatus.paused) return;
    _status = GuidanceStatus.navigating;
    _detector?.reset();
    tts.speak(
      'Navigasyon devam ediyor. $_currentInstruction',
      priority: SpeechPriority.turn,
      force: true,
    );
    notifyListeners();
  }

  /// "Tekrar dinle": son talimatı yeniden okur.
  void repeatInstruction() {
    if (!tts.repeatLast() && _currentInstruction.isNotEmpty) {
      tts.speak(
        _currentInstruction,
        priority: SpeechPriority.turn,
        force: true,
      );
    }
  }

  /// "Neredeyim?": cevabı okur ve döndürür.
  WhereAmIAnswer whereAmI() {
    final answer = describeWhereAmI(
      _currentGraph,
      _lastFix ?? location.lastFix,
      maxAccuracyMeters: config.maxAccuracyMeters,
    );
    tts.speak(answer.text, priority: SpeechPriority.info, force: true);
    return answer;
  }

  /// Rotayı bitirir; ses kesilir, konum dinlenmez.
  Future<void> end() async {
    if (_status == GuidanceStatus.ended) return;
    _status = GuidanceStatus.ended;
    _rerouteTimer?.cancel();
    // İptalin bitmesi beklenmez: konum gelse de durum "ended" olduğu için
    // işlenmez. (Beklemek bazı akışlarda gereksiz yere asılı kalabiliyor.)
    unawaited(_subscription?.cancel());
    _subscription = null;
    await tts.stopAll();
    tts.speak(
      'Rota sonlandırıldı.',
      priority: SpeechPriority.info,
      force: true,
    );
    notifyListeners();
  }

  /// Bir yolu kapatır (ör. inşaat). Kapanan yol kalan rotadaysa yeni rota
  /// hesaplanır. Kapatılan yol rotadaysa true döner.
  bool closeEdge(String edgeId) {
    _currentGraph = _currentGraph.withEdgeClosed(edgeId);
    final route = _route;
    if (route == null) return false;
    final firstRemaining = _nextNodeIndex == 0 ? 0 : _nextNodeIndex - 1;
    final onRoute = route.edges.skip(firstRemaining).any((e) => e.id == edgeId);
    if (onRoute && _status == GuidanceStatus.navigating) {
      _say(
        'Önünüzdeki yol kapatıldı. Yeni rota hesaplanıyor.',
        SpeechPriority.critical,
        HapticPattern.deviation,
      );
      _requestReroute();
      notifyListeners();
    }
    return onRoute;
  }

  // --- İç işleyiş ---

  void _onFix(LocationFix fix) {
    if (_disposed) return;
    _lastFix = fix;
    if (_status != GuidanceStatus.navigating) {
      notifyListeners();
      return;
    }

    final reliable = fix.isAccurate(config.maxAccuracyMeters);
    if (!reliable && !_accuracyLow) {
      _accuracyLow = true;
      _say(
        'Konum doğruluğu düşük. Konum netleşene kadar talimatlar '
        'gecikebilir.',
        SpeechPriority.info,
        HapticPattern.general,
      );
    } else if (reliable && _accuracyLow) {
      _accuracyLow = false;
      _say('Konum doğruluğu düzeldi.', SpeechPriority.info, null);
    }

    // Doğruluk düşükken düğüme varış kararı da verilmez: 30 metre hatalı
    // bir ölçümle erken "sağa dönün" demek tehlikeli olabilir.
    if (reliable) _checkApproach(fix);
    if (_status != GuidanceStatus.navigating) {
      notifyListeners();
      return;
    }

    final deviation = _detector!.update(fix);
    _lastDeviation = deviation;
    switch (deviation.status) {
      case DeviationStatus.deviated:
        if (!_offRoute) {
          _offRoute = true;
          _say(
            'Rotadan çıktınız. Yeni rota hesaplanıyor.',
            SpeechPriority.deviation,
            HapticPattern.deviation,
          );
        }
        _requestReroute();
      case DeviationStatus.onRoute:
        if (_offRoute) {
          _offRoute = false;
          _rerouteTimer?.cancel();
          _say(
            'Rotaya geri döndünüz.',
            SpeechPriority.info,
            HapticPattern.general,
          );
        }
      case DeviationStatus.suspected:
      case DeviationStatus.unreliable:
        break;
    }
    notifyListeners();
  }

  void _checkApproach(LocationFix fix) {
    final route = _route!;
    // Bir düğüm GPS sıçraması yüzünden kaçırılmış olabilir: sıradaki iki
    // düğüme de bakılır, en ilerideki yakın düğüm seçilir.
    final last = route.nodeIds.length - 1;
    final end = _nextNodeIndex + 1 < last ? _nextNodeIndex + 1 : last;
    for (var j = end; j >= _nextNodeIndex; j--) {
      final node = _currentGraph.nodes[route.nodeIds[j]]!;
      if (haversineDistance(fix.point, node.point) <=
          config.arrivalThresholdMeters) {
        _arriveAt(j);
        return;
      }
    }
  }

  void _arriveAt(int index, {String? prefix}) {
    final step = _steps[index];
    _nextNodeIndex = index + 1;
    _currentInstruction = step.instruction;
    final text = prefix == null
        ? step.instruction
        : '$prefix ${step.instruction}';
    if (step.isArrival) {
      _status = GuidanceStatus.arrived;
      _rerouteTimer?.cancel();
      _say(text, SpeechPriority.turn, HapticPattern.arrival);
    } else {
      _say(
        text,
        SpeechPriority.turn,
        step.maneuver.isTurn ? HapticPattern.turn : HapticPattern.general,
      );
    }
  }

  /// Yeniden hesaplamayı en fazla [GuidanceConfig.rerouteMinInterval]'da
  /// bir yapar; süre dolmadıysa dolunca yapılmak üzere zamanlar.
  void _requestReroute() {
    if (_rerouteTimer?.isActive ?? false) return;
    final last = _lastRerouteAt;
    final wait = last == null
        ? Duration.zero
        : config.rerouteMinInterval - _now().difference(last);
    if (wait <= Duration.zero) {
      _reroute();
    } else {
      _rerouteTimer = Timer(wait, _reroute);
    }
  }

  void _reroute() {
    _rerouteTimer = null;
    if (_disposed || _status != GuidanceStatus.navigating) return;
    final fix = _lastFix;
    if (fix == null) return;
    _lastRerouteAt = _now();
    _rerouteCount++;

    // Konuma en yakın düğümden yol aranır. Ona neredeyse eşit uzaklıkta
    // (en fazla 10 metre daha uzak) düğümler de denenir; daha uzaktakiler
    // denenmez: kullanıcının oraya yürüyebileceğini bilmiyoruz (aradaki
    // yol kapalı olabilir).
    final byDistance = [
      for (final node in _currentGraph.nodes.values)
        (node, haversineDistance(fix.point, node.point)),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final candidates = byDistance
        .takeWhile((e) => e.$2 <= byDistance.first.$2 + 10)
        .take(3)
        .map((e) => e.$1);
    RouteResult? route;
    for (final node in candidates) {
      final r = findRoute(_currentGraph, node.id, targetNodeId, edgeCost);
      if (r.found) {
        route = r;
        break;
      }
    }
    if (route == null) {
      _fail(
        'Hedefe ulaşan kullanılabilir bir yol bulunamadı. Lütfen '
        'olduğunuz yerde durun ve yardım isteyin.',
      );
      return;
    }

    _offRoute = false;
    _setRoute(route, userPoint: fix.point);
    final first = _steps.first;
    final distance = haversineDistance(fix.point, first.node.point);
    if (first.isArrival) {
      // Yeni rota tek düğüm: hedefin kendisine yakınız.
      _nextNodeIndex = 0;
      _currentInstruction =
          'Hedef ${first.node.name}, ${approximateDistance(distance)} uzaklıkta.';
      _say(
        'Yeni rota hesaplandı. $_currentInstruction',
        SpeechPriority.turn,
        HapticPattern.general,
      );
    } else if (distance <= config.arrivalThresholdMeters) {
      _arriveAt(0, prefix: 'Yeni rota hesaplandı.');
    } else {
      _nextNodeIndex = 0;
      final direction = _orientationSentence(first.node);
      _currentInstruction = [
        'Önce ${first.node.name} noktasına gidin, '
            '${approximateDistance(distance)}.',
        ?direction,
      ].join(' ');
      _say(
        'Yeni rota hesaplandı. $_currentInstruction',
        SpeechPriority.turn,
        HapticPattern.general,
      );
    }
    notifyListeners();
  }

  void _setRoute(RouteResult route, {required GeoPoint? userPoint}) {
    _route = route;
    _steps = generateInstructions(_currentGraph, route);
    final points = [
      // Yeniden hesaplamada kullanıcının bulunduğu yer de rotaya eklenir;
      // yoksa ilk düğüme yürürken tekrar "rotadan çıktınız" denirdi.
      ?userPoint,
      for (final id in route.nodeIds) _currentGraph.nodes[id]!.point,
    ];
    _detector = DeviationDetector(
      routePoints: points,
      thresholdMeters: config.deviationThresholdMeters,
      requiredConsecutive: config.deviationConsecutiveFixes,
      maxAccuracyMeters: config.maxAccuracyMeters,
    );
    _routeVersion++;
  }

  /// Pusula/hareket yönü biliniyorsa "Sıradaki nokta saat 2 yönünde."
  String? _orientationSentence(CampusNode target) {
    final fix = _lastFix;
    final heading = fix?.heading;
    if (fix == null ||
        heading == null ||
        !fix.isAccurate(config.maxAccuracyMeters)) {
      return null;
    }
    final hour = clockDirectionTo(fix.point, target.point, heading);
    return 'Sıradaki nokta ${clockPhrase(hour)}.';
  }

  void _fail(String message) {
    _status = GuidanceStatus.noRoute;
    _failureMessage = message;
    _currentInstruction = message;
    _rerouteTimer?.cancel();
    _say(message, SpeechPriority.critical, HapticPattern.deviation);
    notifyListeners();
  }

  void _say(String text, SpeechPriority priority, HapticPattern? haptic) {
    final spoken = tts.speak(text, priority: priority);
    // Ses tekrar önleme nedeniyle okunmadıysa titreşim de tekrarlanmaz.
    if (spoken && haptic != null) haptics.play(haptic);
  }

  @override
  void dispose() {
    _disposed = true;
    _rerouteTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}
