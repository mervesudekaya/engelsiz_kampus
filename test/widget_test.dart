import 'dart:convert';

import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/core/widgets/demo_mode_banner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/fakes.dart';
import 'helpers/pump_app.dart';

void main() {
  group('Ana sayfa', () {
    testWidgets('açılır; arama kutusu, Neredeyim kartı ve Demo Modu etiketi '
        'görünür', (tester) async {
      await pumpApp(
        tester,
        size: const Size(400, 1400),
        role: UserRole.volunteer,
      );

      expect(find.text('Nereye gitmek istiyorsun?'), findsOneWidget);
      expect(find.text('Neredeyim?'), findsOneWidget);
      expect(find.text('Sesli Dinle'), findsOneWidget);
      expect(find.text('Ayrıntılar'), findsOneWidget);
      // Uydurma veriyle "Kuzeykent" yazılmaz; alt başlık veri kaynağını söyler.
      expect(find.text('Demo kampüs · uydurma veri'), findsOneWidget);
      expect(find.text('Kuzeykent Kampüsü'), findsNothing);
      // Engel bildirme, yardım ve ayarlar alt menüdeki sekmelerde.
      for (final tab in ['Ana Sayfa', 'Harita', 'Bildir', 'Yardım', 'Profil']) {
        expect(find.text(tab), findsOneWidget, reason: tab);
      }
      // Tüm özellikler hazır: "Yakında" etiketi kalmadı.
      expect(find.text('Yakında'), findsNothing);
      // Geçici "Diğer işlemler" listesi kaldırıldı.
      expect(find.text('Diğer işlemler'), findsNothing);
      expect(find.text('Gönüllü paneli'), findsNothing);
      expect(find.text('Yönetici paneli'), findsNothing);
      expect(find.text('Demo modu · Gerçek veri değil'), findsOneWidget);
    });

    testWidgets('Demo Modu etiketi başka ekranlarda da kalır', (tester) async {
      await pumpApp(
        tester,
        size: const Size(400, 1400),
        role: UserRole.volunteer,
      );
      await tapTab(tester, 'Profil');
      await tester.tap(find.text('Tüm ayarlar'));
      await tester.pumpAndSettle();
      expect(find.text('Merdivenleri asla kullanma'), findsOneWidget);
      expect(find.text('Demo modu · Gerçek veri değil'), findsOneWidget);
    });
  });

  group('Rota oluşturma akışı', () {
    testWidgets('hedef ve başlangıç seçilince karşılaştırma doğru değerleri '
        'gösterir', (tester) async {
      await pumpApp(
        tester,
        size: const Size(400, 1800),
        role: UserRole.volunteer,
      );

      await tester.tap(find.text('Nereye gitmek istiyorsun?'));
      await tester.pumpAndSettle();

      // Türkçe karakter kullanmadan aranır.
      await tester.enterText(find.byType(TextField), 'MUHENDISLIK');
      await tester.pumpAndSettle();
      expect(find.text('1 konum listeleniyor.'), findsOneWidget);
      await tester.tap(find.text('Mühendislik Fakültesi Girişi'));
      await tester.pumpAndSettle();

      expect(find.text('Nereden başlıyorsun?'), findsOneWidget);
      expect(find.text('Hedef: Mühendislik Fakültesi Girişi'), findsOneWidget);
      await tester.tap(find.text('Ana Giriş'));
      await tester.pumpAndSettle();

      expect(find.text('En kısa rota'), findsOneWidget);
      expect(find.text('Erişilebilir rota'), findsOneWidget);
      expect(find.text('Mesafe: 180 metre'), findsOneWidget);
      expect(find.text('Mesafe: 290 metre'), findsOneWidget);
      // 180 / 1,2 = 150 sn; 290 / 1,2 ≈ 242 sn.
      expect(find.text('Tahmini süre: yaklaşık 3 dakika'), findsOneWidget);
      expect(find.text('Tahmini süre: yaklaşık 4 dakika'), findsOneWidget);
      expect(find.text('Merdiven: 12 basamak'), findsOneWidget);
      expect(find.text('Merdiven: yok'), findsOneWidget);
      expect(find.text('Bordür: 1'), findsNWidgets(2));
      expect(find.text('Kesintili kılavuz yüzey: yok'), findsNWidgets(2));
      expect(find.text('Araç geçişi: yok'), findsNWidgets(2));
      expect(
        find.text(
          'Erişilebilir rota 110 metre daha uzun ama merdiven içermiyor.',
        ),
        findsOneWidget,
      );

      // Erişilebilir rotanın adımları.
      await tester.tap(find.widgetWithText(FilledButton, 'Adımları göster'));
      await tester.pumpAndSettle();
      expect(find.text('Erişilebilir rota adımları'), findsOneWidget);
      expect(find.text('1. Ana Giriş (Başlangıç)'), findsOneWidget);
      expect(find.text('4. Rampa Başı'), findsOneWidget);
      expect(
        find.text('6. Mühendislik Fakültesi Girişi (Varış)'),
        findsOneWidget,
      );
      expect(find.text('Yer işareti: Otomatik kayar kapı'), findsOneWidget);
      expect(find.text('Rampa var'), findsWidgets);
    });

    testWidgets('ulaşılamayan hedefte rota yok nedeni yazılır', (tester) async {
      await pumpApp(tester);
      await goTo(tester, AppRoutes.compareRoute('n01', 'n13'));

      expect(find.text('Rota bulunamadı'), findsOneWidget);
      expect(find.textContaining('kullanılabilir bir yol yok'), findsOneWidget);
      expect(find.text('En kısa rota'), findsNothing);
    });

    testWidgets('"merdivenden kaçın" açıkken iki rota da merdivensizdir', (
      tester,
    ) async {
      await pumpApp(
        tester,
        prefs: {'avoidStairs': true},
        size: const Size(400, 1800),
      );
      await goTo(tester, AppRoutes.compareRoute('n01', 'n04'));

      expect(find.textContaining('Merdivenden kaçınma açık'), findsOneWidget);
      expect(find.text('Mesafe: 290 metre'), findsNWidgets(2));
      expect(find.text('Merdiven: 12 basamak'), findsNothing);
      expect(
        find.textContaining('En kısa rota aynı zamanda erişilebilir'),
        findsOneWidget,
      );
    });
  });

  group('Ayarlar', () {
    testWidgets('değişiklikler shared_preferences ile saklanır', (
      tester,
    ) async {
      final prefs = await pumpApp(tester, size: const Size(400, 1400));
      await goTo(tester, AppRoutes.settings);

      await tester.tap(find.text('Merdivenleri asla kullanma'));
      await tester.pumpAndSettle();
      expect(prefs.getBool('avoidStairs'), isTrue);

      await tester.tap(find.text('Yüksek kontrast'));
      await tester.pumpAndSettle();
      expect(prefs.getBool('highContrast'), isTrue);
      final scaffold = tester.element(find.byType(Scaffold).last);
      expect(Theme.of(scaffold).colorScheme.surface, Colors.white);

      await tester.tap(find.text('Büyük (%130)'));
      await tester.pumpAndSettle();
      expect(prefs.getDouble('textScale'), 1.3);
    });

    testWidgets('her değişiklikten sonra sesli onay okunur', (tester) async {
      final speech = FakeSpeechEngine();
      await pumpApp(tester, size: const Size(400, 1400), speech: speech);
      await goTo(tester, AppRoutes.settings);

      await tester.tap(find.text('Merdivenleri asla kullanma'));
      await tester.pumpAndSettle();
      expect(speech.spoken.last, 'Merdivenden kaçınma açıldı.');

      await tester.tap(find.text('Yüksek kontrast'));
      await tester.pumpAndSettle();
      expect(speech.spoken.last, 'Yüksek kontrast açıldı.');

      await tester.tap(find.text('Büyük (%130)'));
      await tester.pumpAndSettle();
      expect(speech.spoken.last, 'Yazı boyutu: Büyük.');
    });
  });

  group('Tema', () {
    testWidgets('telefon karanlık modda olsa da uygulama açık zeminli', (
      tester,
    ) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpApp(tester);
      final scaffold = tester.element(find.byType(Scaffold).last);
      final theme = Theme.of(scaffold);
      expect(theme.brightness, Brightness.light);
      expect(
        theme.scaffoldBackgroundColor.computeLuminance(),
        greaterThan(0.9),
      );
    });
  });

  group('Veri hatası', () {
    testWidgets('doğrulamadan geçemeyen veri anlaşılır hata ekranı gösterir', (
      tester,
    ) async {
      final json = jsonDecode(demoGraphJson) as Map<String, dynamic>;
      (json['edges'] as List).first['toNodeId'] = 'olmayan';
      await pumpApp(tester, graphJson: jsonEncode(json));

      expect(find.text('Kampüs haritası yüklenemedi'), findsOneWidget);
      expect(find.textContaining('hata bulundu'), findsOneWidget);
      expect(find.textContaining('olmayan bir düğüme'), findsOneWidget);
      expect(find.text('Demo modu · Gerçek veri değil'), findsOneWidget);
      expect(find.text('Nereye gitmek istiyorsun?'), findsNothing);
    });

    testWidgets('bozuk JSON da hata ekranı gösterir', (tester) async {
      await pumpApp(tester, graphJson: '{ bozuk');
      expect(find.text('Kampüs haritası yüklenemedi'), findsOneWidget);
      expect(find.textContaining('geçerli bir JSON değil'), findsOneWidget);
    });
  });

  group('Büyük yazı', () {
    // Küçük bir telefon ekranı; sistem yazı boyutu 2 kat.
    const smallPhone = Size(320, 640);
    final screens = {
      'ana sayfa': AppRoutes.home,
      'hedef seçme': AppRoutes.pickTarget,
      'başlangıç seçme': AppRoutes.pickStartFor('n04'),
      'karşılaştırma': AppRoutes.compareRoute('n01', 'n04'),
      'rota yok': AppRoutes.compareRoute('n01', 'n13'),
      'adımlar': AppRoutes.routeSteps('n01', 'n04', 'erisilebilir'),
      'ayarlar': AppRoutes.settings,
    };

    for (final inAppScale in [1.0, 1.5]) {
      for (final MapEntry(key: name, value: location) in screens.entries) {
        testWidgets('$name: sistem yazısı 2x, uygulama yazısı ${inAppScale}x, '
            'taşma yok', (tester) async {
          await pumpApp(
            tester,
            size: smallPhone,
            systemTextScale: 2.0,
            prefs: {'textScale': inAppScale},
          );
          if (location != AppRoutes.home) await goTo(tester, location);
          await scrollToEnd(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('hata ekranı: sistem yazısı 2x, taşma yok', (tester) async {
      await pumpApp(
        tester,
        size: smallPhone,
        systemTextScale: 2.0,
        graphJson: '[]',
      );
      expect(find.text('Kampüs haritası yüklenemedi'), findsOneWidget);
      await scrollToEnd(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Erişilebilirlik', () {
    testWidgets('ana sayfadaki önemli öğelerin anlamlı etiketi var', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(
        tester,
        size: const Size(400, 1400),
        role: UserRole.volunteer,
      );

      expect(
        find.bySemanticsLabel('Nereye gitmek istiyorsun? Hedef seç.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp(r'^Sesli dinle\.')), findsOneWidget);
      expect(
        find.bySemanticsLabel(DemoModeBanner.semanticsText),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('GPS kapalı'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^Neredeyim ayrıntıları\.')),
        findsOneWidget,
      );
      // Alt menü sekmeleri sırasıyla ve seçili durumuyla okunur.
      expect(
        tester.getSemantics(
          find.bySemanticsLabel("Ana Sayfa, sekme, 5 sekmeden 1.'si"),
        ),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(
          find.bySemanticsLabel("Bildir, sekme, 5 sekmeden 3.'sü"),
        ),
        isSemantics(isButton: true, isSelected: false, hasTapAction: true),
      );
      // Tüm özellikler hazır; "Yakında" kartı kalmadı.
      expect(find.bySemanticsLabel(RegExp('Yakında')), findsNothing);
      semantics.dispose();
    });

    testWidgets('konum listesi ve rota butonları ne yapacağını söyler', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, size: const Size(400, 2000));

      await goTo(tester, AppRoutes.pickTarget);
      expect(
        find.bySemanticsLabel(RegExp(r'^Kütüphane Girişi: hedef olarak seç')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Aramayı temizle'), findsNothing);

      await goTo(tester, AppRoutes.pickStartFor('n05'));
      expect(
        find.bySemanticsLabel(
          RegExp(
            r'^Ana Giriş noktasından Kütüphane Girişi noktasına rota oluştur',
          ),
        ),
        findsOneWidget,
      );

      await goTo(tester, AppRoutes.compareRoute('n01', 'n04'));
      expect(
        find.bySemanticsLabel('En kısa rotanın adımlarını göster'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Erişilebilir rotanın adımlarını göster'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    for (final (highContrast, brightness) in [
      (false, Brightness.light),
      (false, Brightness.dark),
      (true, Brightness.light),
      (true, Brightness.dark),
    ]) {
      testWidgets('dokunma alanı, etiket ve kontrast kuralları '
          '(yüksek kontrast: $highContrast, ${brightness.name})', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await pumpApp(
          tester,
          size: const Size(400, 2000),
          prefs: {'highContrast': highContrast},
        );

        for (final location in [
          AppRoutes.home,
          AppRoutes.pickTarget,
          AppRoutes.compareRoute('n01', 'n04'),
          AppRoutes.routeSteps('n01', 'n04', 'kisa'),
          AppRoutes.settings,
        ]) {
          if (location != AppRoutes.home) await goTo(tester, location);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
        semantics.dispose();
      });
    }
  });
}
