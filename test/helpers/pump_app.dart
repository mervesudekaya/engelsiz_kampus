import 'dart:io';

import 'package:engelsiz_kampus/app.dart';
import 'package:engelsiz_kampus/backend/auth/access_policy.dart';
import 'package:engelsiz_kampus/backend/auth/auth_service.dart';
import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/core/data/campus_graph_provider.dart';
import 'package:engelsiz_kampus/core/router/app_router.dart';
import 'package:engelsiz_kampus/core/services/announcer.dart';
import 'package:engelsiz_kampus/core/services/screen_awake.dart';
import 'package:engelsiz_kampus/core/services/service_providers.dart';
import 'package:engelsiz_kampus/core/services/speech_recognizer.dart';
import 'package:engelsiz_kampus/core/settings/app_settings.dart';
import 'package:engelsiz_kampus/core/widgets/app_bottom_nav.dart';
import 'package:engelsiz_kampus/features/map/map_screen.dart';
import 'package:engelsiz_kampus/guidance/haptic_service.dart';
import 'package:engelsiz_kampus/guidance/tts_service.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

final demoGraphJson = File('assets/data/campus_graph_demo.json')
    .readAsStringSync();

/// Uygulamayı gerçek ekranlarıyla açar. Graf dosyası asset yerine diskten
/// okunur (ya da [graphJson] ile değiştirilir); ayarlar sahte
/// shared_preferences'tan gelir.
///
/// [size] mantıksal ekran boyutu, [systemTextScale] telefonun yazı boyutu.
Future<SharedPreferences> pumpApp(
  WidgetTester tester, {
  String? graphJson,
  Map<String, Object> prefs = const {},
  Size size = const Size(400, 800),
  double systemTextScale = 1.0,
  LocationService? location,
  FakeSpeechEngine? speech,
  FakeVibrator? vibrator,
  FakeSpeechRecognizer? recognizer,
  FakeScreenAwake? screenAwake,
  bool screenReaderOn = false,
  List<String>? announcements,
  UserRole role = UserRole.user,
  bool studentSignedIn = false,
  List<Override> overrides = const [],
}) async {
  // Var olan testler ana sayfadan başlar; açılış ekranı testleri
  // 'onboardingDone': false verir.
  SharedPreferences.setMockInitialValues({'onboardingDone': true, ...prefs});
  final sharedPrefs = await SharedPreferences.getInstance();

  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  tester.platformDispatcher.textScaleFactorTestValue = systemTextScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final tts = TtsService(speech ?? FakeSpeechEngine());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sharedPrefs),
        // Gerçek GPS, ses ve titreşim yerine sahteleri. Varsayılan konum
        // servisi "izin verilmedi" der: testler gerçek cihaz izni istemez.
        locationServiceProvider.overrideWithValue(
          location ??
              SimulatedLocationService(
                availability: LocationAvailability.permissionDenied,
              ),
        ),
        ttsServiceProvider.overrideWithValue(tts),
        // Ekran okuyucu açık / kapalı; açıkken duyurular [announcements]'a.
        announcerProvider.overrideWithValue(
          Announcer(
            tts,
            screenReaderOn: () => screenReaderOn,
            sendAnnouncement: (m) => announcements?.add(m),
          ),
        ),
        // Mikrofon: varsayılan "izin yok" (gerçek cihaz izni istenmez).
        speechRecognizerProvider.overrideWithValue(
          recognizer ?? FakeSpeechRecognizer(),
        ),
        screenAwakeProvider.overrideWithValue(screenAwake ?? FakeScreenAwake()),
        hapticServiceProvider.overrideWithValue(
          HapticService(vibrator ?? FakeVibrator()),
        ),
        campusGraphJsonProvider.overrideWith(
          (ref) async => graphJson ?? demoGraphJson,
        ),
        // Harita karoları ağdan indirilmez.
        mapTilesEnabledProvider.overrideWithValue(false),
        // Teste özel ek sahteler (ör. dışa aktarma servisi).
        ...overrides,
      ],
      child: const EngelsizKampusApp(),
    ),
  );
  await tester.pumpAndSettle();
  // Gönüllü / yönetici sekmeli arayüzü görür; öğrenci sade arayüzü.
  if (role != UserRole.user) await signInDemo(tester, role);
  // "Yardım İste" öğrenci maili ile giriş ister.
  if (studentSignedIn) await signInDemoStudent(tester);
  return sharedPrefs;
}

const demoStudentEmail = '123456789@ogr.kastamonu.edu.tr';

/// Demo modunda öğrenci mailiyle giriş yapar (simüle).
Future<void> signInDemoStudent(WidgetTester tester) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(EngelsizKampusApp)),
  );
  await container
      .read(authServiceProvider)
      .signInWithEmail(demoStudentEmail, 'sifre123', kind: AccountKind.student);
  await tester.pumpAndSettle();
}

/// Bir adrese doğrudan gider (ör. AppRoutes.compareRoute('n01', 'n04')).
Future<void> goTo(WidgetTester tester, String location) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(EngelsizKampusApp)),
  );
  container.read(appRouterProvider).push(location);
  await tester.pumpAndSettle();
}

/// Görünen listeyi sonuna kadar kaydırır; böylece tüm öğeler en az bir kez
/// çizilir (taşma hataları ancak çizilen öğede yakalanır).
Future<void> scrollToEnd(WidgetTester tester) async {
  // ListView yoksa (ör. açılış ekranı) herhangi bir kaydırılabilir alan.
  final lists = find.byType(ListView);
  final scrollables = lists.evaluate().isNotEmpty
      ? lists
      : find.byType(SingleChildScrollView);
  if (scrollables.evaluate().isEmpty) return;
  final list = scrollables.last;
  for (var i = 0; i < 15; i++) {
    await tester.drag(list, const Offset(0, -400));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Alt menüden sekme seçer (ör. 'Ana Sayfa', 'Harita', 'Profil').
Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(AppBottomNav), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

/// Demo modunda rolü değiştirir (gönüllü / yönetici ekranlarını denemek
/// için).
Future<void> signInDemo(WidgetTester tester, UserRole role) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(EngelsizKampusApp)),
  );
  (container.read(authServiceProvider) as DemoAuthService).switchRole(role);
  await tester.pumpAndSettle();
}

/// Yığını boşaltıp ana ekrana gider (öğrencide sade ana ekran, gönüllü ve
/// yöneticide sekmeli ana sayfa).
Future<void> goHome(WidgetTester tester) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(EngelsizKampusApp)),
  );
  container.read(appRouterProvider).go('/');
  await tester.pumpAndSettle();
}

/// AppBar'daki geri düğmesine dokunur. (`tester.pageBack()` İngilizce
/// "Back" ipucunu arar; uygulama Türkçe olduğu için ipucu "Geri".)
Future<void> pageBackTr(WidgetTester tester) =>
    tester.tap(find.byType(BackButton).first);

/// Yönetici panelinde bir sekmeyi açar (Özet, Talepler, Bildirimler,
/// Gönüllüler).
Future<void> openAdminTab(WidgetTester tester, String label) async {
  final tab = find.widgetWithText(Tab, label);
  await tester.ensureVisible(tab);
  await tester.pumpAndSettle();
  await tester.tap(tab);
  await tester.pumpAndSettle();
}
