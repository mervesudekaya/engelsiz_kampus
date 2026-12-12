import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/features/about/about_screen.dart';
import 'package:engelsiz_kampus/features/analytics/analytics_export.dart';
import 'package:engelsiz_kampus/features/analytics/export_service.dart';
import 'package:engelsiz_kampus/routing/cost_profiles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/pump_app.dart';

class FakeExportService implements ExportService {
  final exports = <(String, String, String)>[];

  @override
  Future<ExportOutcome> export({
    required String fileName,
    required String mimeType,
    required String content,
  }) async {
    exports.add((fileName, mimeType, content));
    return ExportOutcome.shared;
  }
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> choose(WidgetTester tester, String field, String item) async {
  await tap(
    tester,
    find.widgetWithText(DropdownButtonFormField<String>, field),
  );
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

void main() {
  const tall = Size(400, 5000);

  group('Rota analizi', () {
    testWidgets('yöneticinin Profil sekmesinden açılır; demo etiketi, özet '
        've tablo görünür', (tester) async {
      await pumpApp(tester, size: tall);
      await signInDemo(tester, UserRole.admin);
      await tapTab(tester, 'Profil');
      await tap(tester, find.text('Rota Analizi'));

      expect(
        find.textContaining('$demoDataLabel: $demoDataWarning'),
        findsOneWidget,
      );
      expect(
        find.text('6 çift: 5 çiftte rota bulundu, 1 çiftte bulunamadı.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Ortalama mesafe farkı: +49,0 metre (erişilebilir − en kısa).',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Ortalama engel farkı: -0,6 (erişilebilir − en kısa).'),
        findsOneWidget,
      );
      expect(find.text('Aynı rotanın çıktığı çift: 3.'), findsOneWidget);

      // Tablo başlıkları ve n01→n04 satırı.
      for (final h in [
        'En kısa mesafe (m)',
        'Erişilebilir engel',
        'Mesafe farkı (m)',
        'Rota bulundu mu',
      ]) {
        expect(find.text(h), findsOneWidget, reason: h);
      }
      expect(find.text('180'), findsOneWidget);
      expect(find.text('+110'), findsOneWidget);
      expect(find.text('Hayır'), findsOneWidget); // n01→n13
      expect(find.text('Evet (aynı rota)'), findsNWidgets(3));
    });

    testWidgets('katsayı değişince sonuç ve "önceki" özet güncellenir', (
      tester,
    ) async {
      await pumpApp(tester, size: tall);
      await goTo(tester, AppRoutes.analytics);
      expect(find.textContaining('Önceki katsayılarla'), findsNothing);

      // Merdiven cezasını 50'den 0'a indir.
      for (var i = 0; i < 10; i++) {
        await tap(tester, find.byTooltip('Merdiven cezası azalt'));
      }
      expect(find.text('Merdiven cezası (basamak başına): 0'), findsOneWidget);
      expect(find.text('Aynı rotanın çıktığı çift: 5.'), findsOneWidget);
      expect(
        find.textContaining('Önceki katsayılarla: ortalama mesafe farkı'),
        findsOneWidget,
      );
      // Merdiven cezası 0 olunca azaltma butonu devre dışı.
      final minus = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.remove).first,
      );
      expect(minus.onPressed, isNull);
    });

    testWidgets('hareket kısıtlılığı profili tekerlekli sandalye uyarısı '
        'gösterir', (tester) async {
      await pumpApp(tester, size: tall);
      await goTo(tester, AppRoutes.analytics);
      expect(find.text(wheelchairWarning), findsNothing);

      await tap(tester, find.text('Hareket kısıtlılığı'));
      expect(find.text(wheelchairWarning), findsOneWidget);
      final merdivenYasak = tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Merdiven yasak'),
      );
      expect(merdivenYasak.value, isTrue);
      expect(find.text('Dik eğim cezası (bölüm başına): 80'), findsOneWidget);

      // Elle değiştirince profil "Özel" olur.
      await tap(tester, find.byTooltip('Dik eğim cezası artır'));
      expect(find.text(wheelchairWarning), findsNothing);
      final custom = tester.widget<RadioGroup<CostProfile>>(
        find.byType(RadioGroup<CostProfile>),
      );
      expect(custom.groupValue, CostProfile.custom);
    });

    testWidgets('çift eklenir, aynı nokta reddedilir, çift kaldırılır', (
      tester,
    ) async {
      await pumpApp(tester, size: tall);
      await goTo(tester, AppRoutes.analytics);

      await tap(tester, find.text('Çifti ekle'));
      expect(find.text('Önce başlangıç ve hedef seçin.'), findsOneWidget);

      await choose(tester, 'Başlangıç', 'Kütüphane Girişi');
      await choose(tester, 'Hedef', 'Kütüphane Girişi');
      await tap(tester, find.text('Çifti ekle'));
      expect(find.text('Başlangıç ve hedef aynı olamaz.'), findsOneWidget);

      await choose(tester, 'Hedef', 'Otobüs Durağı');
      await tap(tester, find.text('Çifti ekle'));
      expect(find.text('7. Kütüphane Girişi → Otobüs Durağı'), findsOneWidget);
      expect(find.text('7 çift seçili.'), findsOneWidget);

      // n01→n13 (rota yok) çiftini kaldır.
      await tap(tester, find.byTooltip('3. çifti kaldır'));
      expect(
        find.text('6 çift: 6 çiftte rota bulundu, 0 çiftte bulunamadı.'),
        findsOneWidget,
      );
    });

    testWidgets('kenar bazlı maliyet dökümü ve toplam', (tester) async {
      await pumpApp(tester, size: tall);
      await goTo(tester, AppRoutes.analytics);

      // Varsayılan: 1. çift (Ana Giriş → Mühendislik), erişilebilir rota.
      for (final h in [
        'Uzunluk',
        'Merdiven cezası',
        'Bordür cezası',
        'Yüzey cezası',
        'Araç cezası',
        'Eğim cezası',
        'Toplam',
      ]) {
        expect(find.text(h), findsWidgets, reason: h);
      }
      expect(find.text('e04\nMerkez Meydan – Rampa Başı'), findsOneWidget);
      expect(find.text('305'), findsOneWidget); // toplam maliyet

      await tap(tester, find.text('En kısa rota'));
      expect(
        find.text('e03\nMerkez Meydan – Mühendislik Fakültesi Girişi'),
        findsOneWidget,
      );
      expect(find.text('600'), findsWidgets); // 12 basamak × 50
    });

    testWidgets('CSV ve JSON dışa aktarılır, demo etiketiyle', (tester) async {
      final exporter = FakeExportService();
      await pumpApp(
        tester,
        size: tall,
        overrides: [exportServiceProvider.overrideWithValue(exporter)],
      );
      await goTo(tester, AppRoutes.analytics);

      await tap(tester, find.text('CSV olarak dışa aktar'));
      await tap(tester, find.text('JSON olarak dışa aktar'));
      expect(exporter.exports, hasLength(2));

      final (csvName, csvMime, csv) = exporter.exports[0];
      expect(csvName, matches(RegExp(r'^rota_analizi_demo_\d{8}_\d{4}\.csv$')));
      expect(csvMime, 'text/csv');
      expect(csv, contains('Demo veri'));
      expect('\r\n'.allMatches(csv), hasLength(7)); // başlık + 6 çift

      final (jsonName, jsonMime, json) = exporter.exports[1];
      expect(jsonName, endsWith('.json'));
      expect(jsonMime, 'application/json');
      expect(json, contains('"veri": "Demo veri"'));
      expect(find.textContaining('paylaşıldı.'), findsOneWidget);
    });
  });

  group('Uygulama hakkında', () {
    testWidgets('algoritma, veri kaynakları, OSM atfı ve sınırlılıklar', (
      tester,
    ) async {
      await pumpApp(tester, size: tall, role: UserRole.volunteer);
      await tapTab(tester, 'Profil');
      await tap(tester, find.text('Hakkında'));
      for (final h in [
        'Rota algoritması',
        'Veri kaynakları',
        'OpenStreetMap atfı',
        'Bilinen sınırlılıklar',
      ]) {
        expect(find.text(h), findsOneWidget, reason: h);
      }
      expect(find.textContaining('Dijkstra'), findsOneWidget);
      expect(find.textContaining(osmAttribution), findsOneWidget);
      expect(find.textContaining('ODbL'), findsOneWidget);
      expect(find.textContaining('UYDURMA demo verisi'), findsOneWidget);
      expect(
        find.textContaining('Tekerlekli sandalye ile kullanılabilirlik'),
        findsOneWidget,
      );
      expect(
        find.textContaining('beyaz baston veya refakatçinin yerine geçmez'),
        findsOneWidget,
      );
    });
  });

  group('Erişilebilirlik', () {
    for (final (name, location) in [
      ('rota analizi', AppRoutes.analytics),
      ('hakkında', AppRoutes.about),
    ]) {
      testWidgets('$name: sistem yazısı 2x, uygulama yazısı 1.5x, taşma yok', (
        tester,
      ) async {
        await pumpApp(
          tester,
          size: const Size(320, 640),
          systemTextScale: 2.0,
          prefs: {'textScale': 1.5},
        );
        await goTo(tester, location);
        await scrollToEnd(tester);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$name: dokunma alanı, etiket ve kontrast kuralları', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pumpApp(tester, size: tall);
        await goTo(tester, location);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantics.dispose();
      });
    }

    testWidgets('sonuç tablosu ekran okuyucuya satır başına cümle olarak '
        'okunur', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, size: tall);
      await goTo(tester, AppRoutes.analytics);
      expect(
        find.bySemanticsLabel(
          RegExp(
            r'Ana Giriş → Mühendislik Fakültesi Girişi: en kısa 180 metre, '
            r'2 engel; erişilebilir 290 metre, 1 engel; mesafe farkı \+110 '
            r'metre, engel farkı -1\.',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'Yeni Laboratuvar.*rota bulunamadı')),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });
}
