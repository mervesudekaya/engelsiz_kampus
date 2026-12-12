// Tasarım incelemesi için ekran görüntüleri üretir (gerçek Roboto ve
// Material Icons fontlarıyla):
//   flutter test tool/screenshots_test.dart
// Çıktı: build/screenshots/*.png
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:engelsiz_kampus/app.dart';
import 'package:engelsiz_kampus/backend/auth/auth_service.dart';
import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/help/help_session.dart';
import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/core/router/app_router.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/core/services/speech_recognizer.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/helpers/fakes.dart';
import '../test/helpers/pump_app.dart';
import '../test/helpers/semantics_helpers.dart';

// flutter_tester: <flutter>/bin/cache/artifacts/engine/<platform>/...
final _fontDir =
    '${File(Platform.resolvedExecutable).parent.parent.parent.path}'
    '/material_fonts';

Future<void> _loadFonts() async {
  Future<ByteData> read(String name) async {
    final bytes = File('$_fontDir/$name').readAsBytesSync();
    return ByteData.sublistView(bytes);
  }

  // Yazı ailesi belirtilmeyen metinler testte 'FlutterTest' fontuyla
  // (kutucuk) çizilir; cihazda sistem fontu kullanılır. Görüntü cihaza
  // benzesin diye Roboto her iki adla da yüklenir.
  for (final family in ['Roboto', 'FlutterTest']) {
    final roboto = FontLoader(family);
    for (final f in [
      'roboto-regular.ttf',
      'roboto-medium.ttf',
      'roboto-bold.ttf',
      'roboto-black.ttf',
    ]) {
      roboto.addFont(read(f));
    }
    await roboto.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(read('materialicons-regular.otf'));
  await icons.load();
}

Future<void> _shot(WidgetTester tester, String name) async {
  final element = find.byType(MaterialApp).evaluate().first;
  final image = await tester.runAsync(() => captureImage(element));
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  Directory('build/screenshots').createSync(recursive: true);
  File('build/screenshots/$name.png')
      .writeAsBytesSync(bytes!.buffer.asUint8List());
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(EngelsizKampusApp)));

Future<void> _goTab(WidgetTester tester, String location) async {
  _container(tester).read(appRouterProvider).go(location);
  await tester.pumpAndSettle();
}

/// Gerçek akışla rota: hedef Mühendislik Fakültesi Girişi, başlangıç Ana
/// Giriş; sonra Harita sekmesi.
Future<void> _routeOnMap(WidgetTester tester) async {
  await goTo(tester, AppRoutes.pickStartFor('n04'));
  final start = find.text('Ana Giriş');
  await tester.ensureVisible(start.first);
  await tester.pumpAndSettle();
  await tester.tap(start.first);
  await tester.pumpAndSettle();
  await _goTab(tester, AppRoutes.map);
}

/// Demo: bir gönüllü (ve yönetici) "Müsaitim" der, sonra misafire dönülür.
Future<void> _volunteersAvailable(WidgetTester tester) async {
  final auth = _container(tester).read(authServiceProvider) as DemoAuthService;
  for (final role in [UserRole.volunteer, UserRole.admin]) {
    auth.switchRole(role);
    await auth.setAvailable(true);
  }
  auth.switchRole(staff);
  await tester.pumpAndSettle();
}

/// Aşama 2 görüntülerindeki rol (sekmeli arayüz).
const staff = UserRole.admin;

/// Ekran okuyucunun okuma sırası, ör. "1. Demo Modu… 2. Engelsiz Kampüs…".
final _orders = StringBuffer();

void _recordOrder(WidgetTester tester, String screen) {
  final order = readingOrder(tester);
  final interactive = interactiveLabels(tester).length;
  _orders
    ..writeln('== $screen (etkileşimli öğe: $interactive)')
    ..writeln(
      [for (var i = 0; i < order.length; i++) '${i + 1}. ${order[i]}']
          .join('\n'),
    )
    ..writeln();
}

void main() {
  setUpAll(_loadFonts);
  tearDownAll(() {
    Directory('build/screenshots').createSync(recursive: true);
    File('build/screenshots/okuma_sirasi.txt').writeAsStringSync('$_orders');
  });
  const phone = Size(400, 860);
  final nearGate = SimulatedLocationService(
    initialFix: fixAt(const GeoPoint(39.90020, 32.86000)),
  );

  testWidgets('açılış', (tester) async {
    await pumpApp(tester, size: phone, prefs: {'onboardingDone': false});
    await _shot(tester, '1_acilis');
  });

  // ---- Aşama 2 (gönüllü / yönetici arayüzü): alt menü, Harita & Rota,
  // Gönüllü Desteği, Bildir, Profil. Talep sahibi demo gönüllüden farklı
  // olsun diye yönetici rolüyle.

  testWidgets('alt menü', (tester) async {
    await pumpApp(
      tester,
      size: phone,
      location: nearGate,
      role: staff,
      prefs: {
        'recentTargets': ['n05', 'n04'],
      },
    );
    await _shot(tester, '7_alt_menu');
  });

  testWidgets('harita rota yok', (tester) async {
    await pumpApp(tester, size: phone, location: nearGate, role: staff);
    await tapTab(tester, 'Harita');
    await _shot(tester, '8_harita_rota_yok');
  });

  testWidgets('harita rota var', (tester) async {
    await pumpApp(tester, size: phone, location: nearGate, role: staff);
    await _routeOnMap(tester);
    await _shot(tester, '9_harita_rota_var');
  });

  testWidgets('yardım gönüllü var', (tester) async {
    await pumpApp(tester, size: phone, role: staff);
    await tapTab(tester, 'Yardım');
    await _volunteersAvailable(tester);
    await _shot(tester, '10_yardim_gonullu_var');
  });

  testWidgets('yardım gönüllü yok', (tester) async {
    await pumpApp(tester, size: phone, role: staff);
    await tapTab(tester, 'Yardım');
    await _shot(tester, '11_yardim_gonullu_yok');
  });

  testWidgets('yardım aktif talep', (tester) async {
    await pumpApp(tester, size: phone, location: nearGate, role: staff);
    await tapTab(tester, 'Yardım');
    await _volunteersAvailable(tester);
    await _container(tester)
        .read(helpSessionProvider.notifier)
        .start(HelpType.findEntrance);
    await tester.pumpAndSettle();
    await _shot(tester, '12_yardim_aktif_talep');
  });

  testWidgets('bildir', (tester) async {
    await pumpApp(tester, size: phone, location: nearGate, role: staff);
    await tapTab(tester, 'Bildir');
    await _shot(tester, '13_bildir');
  });

  testWidgets('profil yönetici', (tester) async {
    await pumpApp(tester, size: const Size(400, 1100), role: staff);
    await tapTab(tester, 'Profil');
    // Yönetim ve Araştırma bölümü görünsün.
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    await _shot(tester, '15_profil_yonetici');
  });

  testWidgets('yönetici paneli', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, size: const Size(400, 1100), role: staff);
    await goTo(tester, AppRoutes.admin);
    _recordOrder(tester, 'Yönetici paneli: Özet');
    await _shot(tester, '16_yonetici_paneli');
    for (final (tab, name) in [
      ('Talepler', '16b_yonetici_talepler'),
      ('Bildirimler', '16c_yonetici_bildirimler'),
      ('Gönüllüler', '16d_yonetici_gonulluler'),
    ]) {
      await openAdminTab(tester, tab);
      _recordOrder(tester, 'Yönetici paneli: $tab');
      await _shot(tester, name);
    }
    // Onay penceresi: açıklama ve bitiş tarihi.
    await openAdminTab(tester, 'Bildirimler');
    final approve = find.text('Onayla').first;
    await tester.ensureVisible(approve);
    await tester.pumpAndSettle();
    await tester.tap(approve);
    await tester.pumpAndSettle();
    await _shot(tester, '16e_yonetici_onay');
    semantics.dispose();
  });

  testWidgets('yönetici paneli büyük yazı', (tester) async {
    await pumpApp(
      tester,
      size: const Size(360, 760),
      systemTextScale: 2.0,
      prefs: {'textScale': 1.5},
      role: staff,
    );
    await goTo(tester, AppRoutes.admin);
    await _shot(tester, '16f_yonetici_buyuk_yazi');
  });

  testWidgets('yardım büyük yazı', (tester) async {
    await pumpApp(
      tester,
      size: const Size(360, 760),
      systemTextScale: 2.0,
      role: staff,
    );
    await tapTab(tester, 'Yardım');
    await _volunteersAvailable(tester);
    await _shot(tester, '17_yardim_buyuk_yazi');
  });
  // ---- Aşama 3: öğrencinin sade arayüzü (ekran okuyucu öncelikli)

  final atGate = SimulatedLocationService(
    initialFix: fixAt(const GeoPoint(39.90000, 32.86000)),
  );

  Future<void> student(
    WidgetTester tester, {
    Size size = phone,
    double systemTextScale = 1,
    Map<String, Object> prefs = const {},
    List<ListenResult>? heard,
  }) async {
    await pumpApp(
      tester,
      size: size,
      systemTextScale: systemTextScale,
      prefs: prefs,
      location: atGate,
      recognizer: FakeSpeechRecognizer(heard),
    );
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).first);
    await tester.pumpAndSettle();
  }

  testWidgets('öğrenci ana ekran', (tester) async {
    final semantics = tester.ensureSemantics();
    await student(tester);
    _recordOrder(tester, 'Ana ekran');
    await _shot(tester, '18_ogrenci_ana_ekran');
    await tap(tester, 'Neredeyim?');
    _recordOrder(tester, 'Ana ekran ("Neredeyim?" sonrası)');
    await _shot(tester, '19_ogrenci_neredeyim');
    semantics.dispose();
  });

  testWidgets('öğrenci hedef bulundu', (tester) async {
    final semantics = tester.ensureSemantics();
    await student(
      tester,
      heard: [const Heard('mühendisliğe gitmek istiyorum')],
    );
    await tap(tester, 'Nereye gitmek istiyorsun?');
    _recordOrder(
      tester,
      'Hedef bulundu (sesle: "mühendisliğe gitmek istiyorum")',
    );
    await _shot(tester, '20_ogrenci_hedef_bulundu');
    semantics.dispose();
  });

  testWidgets('öğrenci birden çok eşleşme', (tester) async {
    final semantics = tester.ensureSemantics();
    await student(tester, heard: [const Heard('mühendislik ya da fen')]);
    await tap(tester, 'Nereye gitmek istiyorsun?');
    _recordOrder(tester, 'Birden çok eşleşme (sesle: "mühendislik ya da fen")');
    await _shot(tester, '21_ogrenci_hedef_secenekler');
    semantics.dispose();
  });

  testWidgets('öğrenci hedef listesi', (tester) async {
    final semantics = tester.ensureSemantics();
    await student(
      tester,
      prefs: {
        'targetVisits': ['n05=4', 'n04=2', 'n06=1'],
      },
    );
    await goTo(tester, AppRoutes.pickTarget);
    _recordOrder(tester, 'Hedef listesi (sesle bulunamazsa)');
    await _shot(tester, '22_ogrenci_hedef_listesi');
    semantics.dispose();
  });

  testWidgets('öğrenci navigasyon', (tester) async {
    final semantics = tester.ensureSemantics();
    await student(tester, heard: [const Heard('mühendislik')]);
    await tap(tester, 'Nereye gitmek istiyorsun?');
    await tap(tester, 'Rotayı Başlat');
    _recordOrder(tester, 'Aktif navigasyon');
    await _shot(tester, '23_ogrenci_navigasyon');
    await tap(tester, 'Rotayı Bitir');
    _recordOrder(tester, 'Rotayı bitirme onayı');
    await _shot(tester, '24_ogrenci_navigasyon_bitir');
    semantics.dispose();
  });

  testWidgets('öğrenci yardım 3 adım', (tester) async {
    final semantics = tester.ensureSemantics();
    await student(tester);
    await tap(tester, 'Yardım İste');
    // Giriş yoksa önce sade giriş ekranı açılır.
    _recordOrder(tester, 'Yardım için giriş');
    await _shot(tester, '25a_ogrenci_yardim_giris');
    await signInDemoStudent(tester);
    await goHome(tester);
    await tap(tester, 'Yardım İste');
    _recordOrder(tester, 'Yardım 1. adım');
    await _shot(tester, '25_ogrenci_yardim_1_tur');
    await tap(tester, 'Kayboldum');
    _recordOrder(tester, 'Yardım 2. adım');
    await _shot(tester, '26_ogrenci_yardim_2_onay');
    await tap(tester, 'Evet, yardım iste');
    _recordOrder(tester, 'Yardım 3. adım (gönüllü aranıyor)');
    await _shot(tester, '27_ogrenci_yardim_3_araniyor');
    // Bir gönüllünün kabulü (ad ve kendi konumundan tahmini süreyle):
    // demo gönüllü hesabı adına servis üzerinden.
    final c = _container(tester);
    final request = c.read(helpSessionProvider).request!;
    await c
        .read(helpServiceProvider)
        .accept(
          request.id,
          DemoAuthService.demoUids[UserRole.volunteer]!,
          volunteerName: 'Ayşe',
          etaMinutes: 3,
        );
    await tester.pumpAndSettle();
    _recordOrder(tester, 'Yardım 3. adım (kabul edildi)');
    await _shot(tester, '28_ogrenci_yardim_3_kabul');
    semantics.dispose();
  });

  testWidgets('öğrenci engel bildir', (tester) async {
    final semantics = tester.ensureSemantics();
    await student(tester, size: const Size(400, 940));
    await tap(tester, 'Engel Bildir');
    _recordOrder(tester, 'Engel bildir: kategori');
    await _shot(tester, '29_ogrenci_engel_bildir');
    await tap(tester, 'Kazı/inşaat');
    _recordOrder(tester, 'Engel bildir: onay');
    await _shot(tester, '30_ogrenci_engel_onay');
    await tap(tester, 'Evet, gönder');
    _recordOrder(tester, 'Engel bildir: gönderildi');
    await _shot(tester, '31_ogrenci_engel_gonderildi');
    semantics.dispose();
  });

  testWidgets('öğrenci ayarlar', (tester) async {
    final semantics = tester.ensureSemantics();
    await student(tester);
    await tap(tester, 'Ayarlar');
    _recordOrder(tester, 'Ayarlar');
    await _shot(tester, '32_ogrenci_ayarlar');
    semantics.dispose();
  });

  testWidgets('öğrenci büyük yazı', (tester) async {
    await student(tester, size: const Size(360, 760), systemTextScale: 2.0);
    await _shot(tester, '33_ogrenci_ana_ekran_buyuk_yazi');
  });

  // En büyük yazı: uygulama içi "Çok büyük" (%150) ve sistem %200.
  group('öğrenci en büyük yazı', () {
    const small = Size(360, 760);
    Future<void> biggest(WidgetTester tester, {List<ListenResult>? heard}) =>
        student(
          tester,
          size: small,
          systemTextScale: 2.0,
          prefs: {'textScale': 1.5},
          heard: heard,
        );

    testWidgets('ana ekran', (tester) async {
      await biggest(tester);
      await _shot(tester, '40_buyuk_yazi_ana_ekran');
    });

    testWidgets('navigasyon', (tester) async {
      await biggest(tester);
      await goTo(tester, AppRoutes.navigate('n01', 'n04', 'erisilebilir'));
      await _shot(tester, '41_buyuk_yazi_navigasyon');
    });

    testWidgets('yardım', (tester) async {
      await biggest(tester);
      await goTo(tester, AppRoutes.help);
      await _shot(tester, '46_buyuk_yazi_yardim_giris');
      await signInDemoStudent(tester);
      await goHome(tester);
      await goTo(tester, AppRoutes.help);
      await _shot(tester, '42_buyuk_yazi_yardim_tur');
      await tap(tester, 'Kayboldum');
      await _shot(tester, '43_buyuk_yazi_yardim_onay');
      await tap(tester, 'Evet, yardım iste');
      await _shot(tester, '44_buyuk_yazi_yardim_durum');
    });

    testWidgets('engel bildir', (tester) async {
      await biggest(tester);
      await goTo(tester, AppRoutes.quickReport);
      await _shot(tester, '45_buyuk_yazi_engel_bildir');
    });
  });

  testWidgets('öğrenci yüksek kontrast', (tester) async {
    await student(tester, prefs: {'highContrast': true});
    await _shot(tester, '34_ogrenci_ana_ekran_yuksek_kontrast');
  });

  // Telefon karanlık moddayken de uygulama açık zeminle açılır.
  testWidgets('öğrenci, telefon karanlık modda', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await student(tester);
    await _shot(tester, '35_ogrenci_ana_ekran_telefon_karanlik_mod');
  });

  // Gönüllü paneli: gelen talep, sürmekte olan yardım (rota haritası),
  // müsait değil.
  group('gönüllü paneli', () {
    Future<ProviderContainer> panel(WidgetTester tester, Size size) async {
      await pumpApp(tester, size: size, location: nearGate);
      await signInDemo(tester, UserRole.volunteer);
      await goTo(tester, AppRoutes.volunteer);
      return _container(tester);
    }

    Future<void> incoming(ProviderContainer c, WidgetTester tester) async {
      await (c.read(authServiceProvider) as DemoAuthService).setAvailable(
        true,
        latitude: 39.90020,
        longitude: 32.86000,
      );
      await c
          .read(helpServiceProvider)
          .create(
            HelpRequest(
              id: 'h1',
              requesterUid: 'baska-ogrenci',
              type: HelpType.lost,
              status: HelpStatus.open,
              areaLabel: 'Mühendislik Fakültesi yakını',
              approxLatitude: 39.90110,
              approxLongitude: 32.86050,
              createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
              stage: HelpStage.nearby,
              targetUids: [DemoAuthService.demoUids[UserRole.volunteer]!],
            ),
          );
      await tester.pumpAndSettle();
    }

    testWidgets('müsait değil', (tester) async {
      final semantics = tester.ensureSemantics();
      await panel(tester, phone);
      _recordOrder(tester, 'Gönüllü paneli (müsait değil)');
      await _shot(tester, '50_gonullu_musait_degil');
      semantics.dispose();
    });

    testWidgets('gelen talep', (tester) async {
      final semantics = tester.ensureSemantics();
      final c = await panel(tester, const Size(400, 1000));
      await incoming(c, tester);
      _recordOrder(tester, 'Gönüllü paneli (gelen talep)');
      await _shot(tester, '51_gonullu_gelen_talep');
      semantics.dispose();
    });

    testWidgets('yardım sürüyor', (tester) async {
      final semantics = tester.ensureSemantics();
      final c = await panel(tester, const Size(400, 1300));
      await incoming(c, tester);
      final accept = find.text('Talebi Kabul Et');
      await tester.ensureVisible(accept);
      await tester.tap(accept);
      await tester.pumpAndSettle();
      await c
          .read(helpServiceProvider)
          .shareLocation(
            HelpLocation(
              requestId: 'h1',
              requesterUid: 'baska-ogrenci',
              volunteerUid: DemoAuthService.demoUids[UserRole.volunteer]!,
              latitude: 39.90105,
              longitude: 32.86060,
              accuracyMeters: 6,
              updatedAt: DateTime.now(),
            ),
          );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await tester.pumpAndSettle();
      _recordOrder(tester, 'Gönüllü paneli (yardım sürüyor)');
      await _shot(tester, '52_gonullu_yardim_suruyor');
      semantics.dispose();
    });
  });
}
