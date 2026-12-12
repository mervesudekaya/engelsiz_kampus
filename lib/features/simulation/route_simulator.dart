import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/text/turkish_text.dart';
import '../../guidance/guidance_engine.dart';
import '../../guidance/instruction_generator.dart';
import '../../location/geo_utils.dart';
import '../../location/location_service.dart';

/// Simülasyonda yürüyen sanal kullanıcı.
///
/// Ayrı bir animasyon değildir: her adımda [SimulatedLocationService]'e
/// sahte bir konum verir, gerçek [GuidanceEngine] bu konumu GPS'ten
/// gelmiş gibi işler. Sanal kullanıcı motorun o anki rotasını izler;
/// yeniden rota hesaplanınca yeni rotaya kendiliğinden geçer.
class RouteSimulator extends ChangeNotifier {
  final SimulatedLocationService location;
  final GuidanceEngine engine;
  final Duration tick;
  final math.Random _random;
  final DateTime Function() _now;

  /// Normal ve düşürülmüş GPS doğruluğu (metre).
  static const goodAccuracy = 5.0;
  static const poorAccuracy = 35.0;

  /// Simülasyon hız seçenekleri (yürüme hızının katı).
  static const speedOptions = [1.0, 2.0, 5.0];

  /// Sapma oluşturulunca rotadan bu kadar uzaklaşılır (metre).
  static const deviationDistance = 40.0;

  RouteSimulator({
    required this.location,
    required this.engine,
    required GeoPoint startPoint,
    this.tick = const Duration(seconds: 1),
    math.Random? random,
    DateTime Function()? now,
  }) : _position = startPoint,
       _random = random ?? math.Random(),
       _now = now ?? DateTime.now;

  GeoPoint _position;
  double _heading = 0;
  Timer? _timer;
  double _speed = 1.0;
  bool _lowAccuracy = false;
  double _deviationLeft = 0;
  double? _deviationBearing;
  int? _deviationRouteVersion;
  String? _lastAction;

  GeoPoint get position => _position;
  bool get isRunning => _timer?.isActive ?? false;
  double get speed => _speed;
  bool get lowAccuracy => _lowAccuracy;

  /// Sapma sürüyor mu (uzaklaşıyor ya da yeni rotayı bekliyor)?
  bool get isDeviating => _deviationBearing != null;

  /// Son kontrolün ekranda gösterilecek açıklaması.
  String? get lastAction => _lastAction;

  /// Saniyede yürünen mesafe.
  double get metersPerTick =>
      walkingSpeedMetersPerSecond * _speed * tick.inMilliseconds / 1000;

  void start() {
    if (isRunning) return;
    _timer = Timer.periodic(tick, (_) => step());
    _lastAction = 'Simülasyon başladı.';
    _emit();
    notifyListeners();
  }

  void pause() {
    _timer?.cancel();
    _timer = null;
    _lastAction = 'Simülasyon duraklatıldı.';
    notifyListeners();
  }

  void setSpeed(double value) {
    _speed = value;
    _lastAction = 'Hız: ${_speedLabel(value)}.';
    notifyListeners();
  }

  static String _speedLabel(double v) => '${v.toStringAsFixed(0)} kat';

  void setLowAccuracy(bool value) {
    _lowAccuracy = value;
    _lastAction = value
        ? 'GPS doğruluğu düşürüldü (±${poorAccuracy.round()} metre).'
        : 'GPS doğruluğu normale döndü.';
    _emit();
    notifyListeners();
  }

  /// Sanal kullanıcıyı sıradaki düğümün üzerine taşır.
  void skipToNextNode() {
    final next = engine.nextNode;
    if (next == null) {
      _lastAction = 'Atlanacak düğüm yok.';
    } else {
      _heading = bearingDegrees(_position, next.point);
      _position = next.point;
      _cancelDeviation();
      _lastAction = '${next.name} noktasına atlandı.';
      _emit();
    }
    notifyListeners();
  }

  /// Sanal kullanıcı yürüme yönüne dik olarak rotadan uzaklaşır; yeni rota
  /// hesaplanana kadar orada bekler.
  void createDeviation() {
    final next = engine.nextNode;
    final forward = next == null
        ? _heading
        : bearingDegrees(_position, next.point);
    _deviationBearing = normalizeDegrees(forward + 90);
    _deviationLeft = deviationDistance;
    _deviationRouteVersion = engine.routeVersion;
    _lastAction =
        'Sapma oluşturuldu: rotanın '
        '${deviationDistance.round()} metre sağına gidiliyor.';
    notifyListeners();
  }

  /// Kullanıcının önündeki ilk yolu kapatır. Kapatılan yolu anlatan
  /// cümleyi döndürür; kapatılacak yol yoksa null.
  String? closeRoad() {
    final route = engine.route;
    final index = engine.nextNodeIndex;
    if (route == null || index >= route.edges.length) {
      _lastAction = 'Önünüzde kapatılacak yol yok.';
      notifyListeners();
      return null;
    }
    // Sıradaki düğümden sonraki yol kapatılır: kullanıcı henüz o yola
    // girmemiştir, motor yeni rotayı vaktinde bulabilir.
    final edge = route.edges[index];
    final from = engine.graph.nodes[edge.fromNodeId]!.name;
    final to = engine.graph.nodes[edge.toNodeId]!.name;
    engine.closeEdge(edge.id);
    _lastAction = 'Yol kapatıldı: $from – $to.';
    notifyListeners();
    return _lastAction;
  }

  void _cancelDeviation() {
    _deviationBearing = null;
    _deviationLeft = 0;
    _deviationRouteVersion = null;
  }

  /// Bir simülasyon adımı: konumu ilerletir ve yayınlar. Testlerde
  /// zamanlayıcı olmadan da çağrılabilir.
  void step() {
    final deviationBearing = _deviationBearing;
    if (deviationBearing != null) {
      if (engine.routeVersion != _deviationRouteVersion) {
        // Motor yeni rota hesapladı: sanal kullanıcı yeni rotayı izler.
        _cancelDeviation();
      } else if (_deviationLeft > 0) {
        final move = math.min(metersPerTick, _deviationLeft);
        _position = offsetPoint(_position, deviationBearing, move);
        _heading = deviationBearing;
        _deviationLeft -= move;
      }
    }
    if (_deviationBearing == null &&
        engine.status == GuidanceStatus.navigating) {
      final next = engine.nextNode;
      if (next != null) {
        final distance = haversineDistance(_position, next.point);
        if (distance <= metersPerTick) {
          _position = next.point;
        } else {
          _heading = bearingDegrees(_position, next.point);
          _position = offsetPoint(_position, _heading, metersPerTick);
        }
      }
    }
    _emit();
    notifyListeners();
  }

  void _emit() {
    final accuracy = _lowAccuracy ? poorAccuracy : goodAccuracy;
    // Gerçek GPS gibi küçük sapmalar: doğruluk düşükken çok daha büyük.
    final jitter = _lowAccuracy ? 20.0 : 1.5;
    final noisy = offsetPoint(
      _position,
      _random.nextDouble() * 360,
      _random.nextDouble() * jitter,
    );
    location.emit(
      LocationFix(
        point: noisy,
        accuracyMeters: accuracy,
        heading: _heading,
        timestamp: _now(),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
