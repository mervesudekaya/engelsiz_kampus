import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';

import 'geo_utils.dart';

/// Tek bir konum ölçümü.
class LocationFix {
  final GeoPoint point;

  /// Yatay doğruluk yarıçapı (metre). Bilinmiyorsa null; null doğruluk
  /// "güvenilmez" kabul edilir.
  final double? accuracyMeters;

  /// Kullanıcının baktığı / yürüdüğü yön (0 = kuzey). Bilinmiyorsa null.
  final double? heading;

  final DateTime timestamp;

  const LocationFix({
    required this.point,
    required this.accuracyMeters,
    required this.timestamp,
    this.heading,
  });

  /// Doğruluk [maxAccuracyMeters]'den iyi mi? (küçük = iyi)
  bool isAccurate(double maxAccuracyMeters) {
    final accuracy = accuracyMeters;
    return accuracy != null && accuracy <= maxAccuracyMeters;
  }

  @override
  String toString() => 'LocationFix($point, ±$accuracyMeters m)';
}

/// Konum alınabilir mi? Alınamıyorsa nedeni.
enum LocationAvailability {
  available,

  /// Telefonun konum servisi (GPS) kapalı.
  serviceDisabled,

  /// Kullanıcı izin vermedi (yeniden sorulabilir).
  permissionDenied,

  /// Kullanıcı izni kalıcı olarak reddetti; yalnızca ayarlardan açılabilir.
  permissionDeniedForever,

  /// Bu platformda konum yok ya da beklenmeyen bir hata oluştu.
  unsupported;

  bool get isAvailable => this == available;

  /// Kullanıcıya gösterilecek açıklama.
  String get message => switch (this) {
    available => 'Konum alınabiliyor.',
    serviceDisabled =>
      'Telefonunuzun konum servisi kapalı. Açmak için telefon ayarlarına '
          'gidin veya başlangıç noktasını listeden seçin.',
    permissionDenied =>
      'Konum izni verilmedi. Başlangıç noktasını listeden seçebilirsiniz.',
    permissionDeniedForever =>
      'Konum izni kalıcı olarak reddedilmiş. İzni uygulama ayarlarından '
          'açabilir veya başlangıç noktasını listeden seçebilirsiniz.',
    unsupported =>
      'Bu cihazda konum alınamıyor. Başlangıç noktasını listeden seçin.',
  };
}

/// Konum kaynağı. Navigasyon motoru yalnızca bu arayüzü bilir; böylece
/// gerçek GPS ile simülasyon birbirinin yerine kullanılabilir.
abstract class LocationService {
  /// Konum kullanılabilir mi? Gerekirse kullanıcıdan izin ister.
  Future<LocationAvailability> ensureAvailable();

  /// Sürekli konum akışı (yayın akışı: birden çok dinleyici olabilir).
  Stream<LocationFix> get fixes;

  /// Tek seferlik güncel konum. Alınamazsa null.
  Future<LocationFix?> currentFix({
    Duration timeout = const Duration(seconds: 15),
  });

  /// Akıştan gelen son ölçüm (yoksa null).
  LocationFix? get lastFix;

  Future<void> dispose();
}

/// Telefonun GPS'i (geolocator) ve pusulası (flutter_compass).
///
/// Pusula yönü varsa her konuma eklenir; yoksa GPS'in hareket yönü
/// (yürürken) kullanılır, o da yoksa yön null kalır.
class GpsLocationService implements LocationService {
  StreamController<LocationFix>? _controller;
  StreamSubscription<Position>? _positionSub;
  StreamSubscription<CompassEvent>? _compassSub;
  double? _compassHeading;
  LocationFix? _lastFix;

  @override
  LocationFix? get lastFix => _lastFix;

  @override
  Future<LocationAvailability> ensureAvailable() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocationAvailability.serviceDisabled;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      return switch (permission) {
        LocationPermission.always ||
        LocationPermission.whileInUse => LocationAvailability.available,
        LocationPermission.deniedForever =>
          LocationAvailability.permissionDeniedForever,
        LocationPermission.denied => LocationAvailability.permissionDenied,
        LocationPermission.unableToDetermine =>
          LocationAvailability.unsupported,
      };
    } catch (e) {
      debugPrint('Konum izni kontrol edilemedi: $e');
      return LocationAvailability.unsupported;
    }
  }

  LocationSettings get _settings {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 1),
        // Ekran kilitlenince de konum gelsin (navigasyon sesle sürsün):
        // konum dinlenirken kalıcı bir bildirim gösteren ön plan hizmeti.
        // Konum yalnızca uygulama açıkken başlatılan dinlemede alınır;
        // "her zaman" konum izni istenmez.
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Engelsiz Kampüs',
          notificationText:
              'Sesli yönlendirme sürüyor; konumunuz kullanılıyor.',
          notificationChannelName: 'Sesli yönlendirme',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        activityType: ActivityType.fitness,
        distanceFilter: 0,
        pauseLocationUpdatesAutomatically: false,
        // Ekran kilitliyken de konum gelsin; durum çubuğunda mavi gösterge.
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.best);
  }

  LocationFix _toFix(Position p) {
    // GPS hareket yönü yalnızca yürürken anlamlıdır (hız > ~0,5 m/sn).
    final gpsHeading = p.speed > 0.5 && p.heading >= 0 ? p.heading : null;
    return LocationFix(
      point: GeoPoint(p.latitude, p.longitude),
      accuracyMeters: p.accuracy > 0 ? p.accuracy : null,
      heading: _compassHeading ?? gpsHeading,
      timestamp: p.timestamp,
    );
  }

  @override
  Stream<LocationFix> get fixes {
    final controller = _controller ??= StreamController<LocationFix>.broadcast(
      onListen: _startListening,
      onCancel: _stopListening,
    );
    return controller.stream;
  }

  void _startListening() {
    try {
      _compassSub = FlutterCompass.events?.listen(
        (event) {
          final heading = event.heading;
          _compassHeading = heading == null ? null : normalizeDegrees(heading);
        },
        // Pusulası olmayan cihazda hata gelebilir; yön olmadan devam edilir.
        onError: (Object _) => _compassHeading = null,
      );
    } catch (_) {
      _compassHeading = null;
    }
    _positionSub = Geolocator.getPositionStream(locationSettings: _settings)
        .listen((position) {
          final fix = _toFix(position);
          _lastFix = fix;
          _controller?.add(fix);
        }, onError: (Object error) => _controller?.addError(error));
  }

  Future<void> _stopListening() async {
    await _positionSub?.cancel();
    await _compassSub?.cancel();
    _positionSub = null;
    _compassSub = null;
  }

  @override
  Future<LocationFix?> currentFix({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: timeout,
        ),
      );
      final fix = _toFix(position);
      _lastFix = fix;
      return fix;
    } catch (e) {
      debugPrint('Konum alınamadı: $e');
      return _lastFix;
    }
  }

  @override
  Future<void> dispose() async {
    await _stopListening();
    await _controller?.close();
    _controller = null;
  }
}

/// Simülasyon: konumu GPS yerine [emit] ile dışarıdan alır. Simülasyon
/// ekranı ve testler bu servis üzerinden gerçek navigasyon motoruna
/// sahte konum verir.
class SimulatedLocationService implements LocationService {
  final _controller = StreamController<LocationFix>.broadcast();
  LocationFix? _lastFix;

  /// Testlerde "izin verilmedi" gibi durumları denemek için.
  LocationAvailability availability;

  SimulatedLocationService({
    this.availability = LocationAvailability.available,
    LocationFix? initialFix,
  }) : _lastFix = initialFix;

  @override
  LocationFix? get lastFix => _lastFix;

  @override
  Future<LocationAvailability> ensureAvailable() async => availability;

  @override
  Stream<LocationFix> get fixes => _controller.stream;

  @override
  Future<LocationFix?> currentFix({
    Duration timeout = const Duration(seconds: 15),
  }) async => availability.isAvailable ? _lastFix : null;

  /// Yeni bir sahte konum yayınlar.
  void emit(LocationFix fix) {
    _lastFix = fix;
    if (!_controller.isClosed) _controller.add(fix);
  }

  @override
  Future<void> dispose() => _controller.close();
}
