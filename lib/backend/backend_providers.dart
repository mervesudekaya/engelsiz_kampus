import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/data/campus_graph_provider.dart';
import '../models/campus_graph.dart';
import 'admin/volunteer_directory.dart';
import 'auth/auth_service.dart';
import 'backend_mode.dart';
import 'help/help_service.dart';
import 'local/local_store.dart';
import 'models/app_user.dart';
import 'models/help_request.dart';
import 'models/obstacle_report.dart';
import 'push/push_service.dart';
import 'reports/report_repository.dart';

/// Demo modunun bellek içi veritabanı.
class LocalBackend {
  final reports = LocalCollection<ObstacleReport>();
  final obstacles = LocalCollection<ActiveObstacle>();
  final helpRequests = LocalCollection<HelpRequest>();
  final helpLocations = LocalCollection<HelpLocation>();
}

final localBackendProvider = Provider<LocalBackend>((ref) => LocalBackend());

/// Demo modunda "internet yokmuş gibi davran" anahtarı (çevrimdışı
/// kuyruğu denemek için). Firebase modunda etkisizdir.
final demoOfflineProvider = NotifierProvider<DemoOfflineController, bool>(
  DemoOfflineController.new,
);

class DemoOfflineController extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

/// Demo: "müsait" sayılan simüle gönüllüler (kampüsün farklı yerlerinde),
/// kademeli destek aşamaları denensin diye. Hiçbiri gerçek kişi değildir;
/// talep onlara gitmez. Testler boş liste vererek "kimse yok" senaryosunu
/// dener.
const demoSimulatedVolunteers = [
  VolunteerPresence(
    uid: 'demo-sim-1',
    approxLatitude: 39.9013,
    approxLongitude: 32.8605,
  ),
  VolunteerPresence(
    uid: 'demo-sim-2',
    approxLatitude: 39.9018,
    approxLongitude: 32.8600,
  ),
  VolunteerPresence(
    uid: 'demo-sim-3',
    approxLatitude: 39.9006,
    approxLongitude: 32.8608,
  ),
  VolunteerPresence(
    uid: 'demo-sim-4',
    approxLatitude: 39.9022,
    approxLongitude: 32.8610,
  ),
];

final demoSimulatedVolunteersProvider = Provider<List<VolunteerPresence>>(
  (ref) => demoSimulatedVolunteers,
);

bool _isFirebase(Ref ref) =>
    ref.watch(backendModeProvider) == BackendMode.firebase;

final authServiceProvider = Provider<AuthService>((ref) {
  if (_isFirebase(ref)) {
    return FirebaseAuthService(
      FirebaseAuth.instance,
      FirebaseFirestore.instance,
    );
  }
  final demo = DemoAuthService()
    ..isOffline = (() => ref.read(demoOfflineProvider))
    ..simulatedVolunteers = (() => ref.read(demoSimulatedVolunteersProvider));
  ref.listen(demoOfflineProvider, (_, _) => demo.notifyPresenceChanged());
  return demo;
});

/// Müsait gönüllü sayısı (Gönüllü Desteği rozeti).
final availableVolunteersProvider = StreamProvider<VolunteerAvailability>(
  (ref) => ref.watch(authServiceProvider).watchAvailableVolunteers(),
);

/// Oturumdaki kullanıcı ve rolü. Firebase modunda oturum yoksa anonim
/// oturum açılır (üyelik gerekmez).
final currentUserProvider = StreamProvider<AppUser?>((ref) {
  final auth = ref.watch(authServiceProvider);
  // İlk açılışta internet yoksa anonim giriş başarısız olabilir; uygulama
  // yine çalışır, bildirimler kuyrukta bekler.
  unawaited(auth.ensureSignedIn().catchError((Object _) => null));
  return auth.watchUser();
});

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  if (_isFirebase(ref)) {
    return FirebaseReportRepository(FirebaseFirestore.instance);
  }
  final local = ref.watch(localBackendProvider);
  return LocalReportRepository(
    reports: local.reports,
    obstacles: local.obstacles,
    isOffline: () => ref.read(demoOfflineProvider),
  );
});

final helpServiceProvider = Provider<HelpService>((ref) {
  if (_isFirebase(ref)) return FirebaseHelpService(FirebaseFirestore.instance);
  final local = ref.watch(localBackendProvider);
  return LocalHelpService(
    requests: local.helpRequests,
    locations: local.helpLocations,
  );
});

/// Yönetici: gönüllü listesi ve pasife alma.
final volunteerDirectoryProvider = Provider<VolunteerDirectory>((ref) {
  if (_isFirebase(ref)) {
    return FirebaseVolunteerDirectory(FirebaseFirestore.instance);
  }
  return DemoVolunteerDirectory(
    auth: ref.watch(authServiceProvider),
    simulated: () => ref.read(demoSimulatedVolunteersProvider),
  );
});

final pushServiceProvider = Provider<PushService>(
  (ref) => _isFirebase(ref)
      ? FirebasePushService(
          FirebaseMessaging.instance,
          FirebaseFirestore.instance,
        )
      : NoopPushService(),
);

/// Yönetici onaylı engeller (süresi dolmuşlar dahil).
final activeObstaclesProvider = StreamProvider<List<ActiveObstacle>>(
  (ref) => ref.watch(reportRepositoryProvider).watchActiveObstacles(),
);

/// Şu an kapalı sayılan kenarlar. Bir engelin süresi dolunca bu sağlayıcı
/// kendini yeniler ve kenar yeniden açılır.
final closedEdgeIdsProvider = Provider<Set<String>>((ref) {
  final obstacles = ref.watch(activeObstaclesProvider).value ?? const [];
  final now = DateTime.now();
  final active = obstacles.where((o) => o.isActiveAt(now)).toList();
  if (active.isNotEmpty) {
    final nextExpiry = active
        .map((o) => o.expiresAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final timer = Timer(
      nextExpiry.difference(now) + const Duration(seconds: 1),
      ref.invalidateSelf,
    );
    ref.onDispose(timer.cancel);
  }
  return {for (final o in active) o.edgeId};
});

/// Rota hesabında kullanılan graf: kampüs verisi + onaylı engellerle
/// kapatılmış kenarlar. Kullanıcı bildirimleri (pending) grafı DEĞİŞTİRMEZ.
final routingGraphProvider = Provider<CampusGraph>((ref) {
  final graph = ref.watch(campusGraphProvider).requireValue;
  final closed = ref.watch(closedEdgeIdsProvider);
  return closed.isEmpty ? graph : graph.withEdgesClosed(closed);
});
