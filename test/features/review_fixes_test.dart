import 'package:engelsiz_kampus/backend/help/help_session.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/core/widgets/demo_mode_banner.dart';
import 'package:engelsiz_kampus/features/report/report_screen.dart';
import 'package:engelsiz_kampus/features/student/student_home_screen.dart';
import 'package:engelsiz_kampus/location/geo_utils.dart';
import 'package:engelsiz_kampus/location/location_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';
import '../helpers/semantics_helpers.dart';

/// Kullanıcı değerlendirmesinden gelen düzeltmeler: demo metinleri, büyük
/// yazı, dil ve "Listeden Hedef Seç".
void main() {
  const atMainGate = GeoPoint(39.90000, 32.86000);

  group('Demo metinleri', () {
    test('demo modunda gerçek işlem izlenimi veren ifade yok', () {
      final texts = [
        for (final s in HelpStatus.values) helpStatusMessage(s, demo: true),
        reportDemoMessage,
      ];
      for (final t in texts) {
        final lower = t.toLowerCase();
        expect(t, startsWith('Demo:'), reason: t);
        for (final banned in [
          'iletildi',
          'yanında',
          'yolda',
          'kabul etti',
          'alındı',
        ]) {
          expect(lower, isNot(contains(banned)), reason: t);
        }
      }
    });

    test('demo şeridini ekran okuyucu kısaca okur', () {
      expect(DemoModeBanner.semanticsText, 'Demo modu');
    });
  });

  group('Dil', () {
    testWidgets('sistem etiketleri Türkçe ("Dismiss" yok)', (tester) async {
      await pumpApp(tester);
      final context = tester.element(find.byType(Scaffold).last);
      final l10n = MaterialLocalizations.of(context);
      expect(l10n.modalBarrierDismissLabel, isNot('Dismiss'));
      expect(l10n.backButtonTooltip, isNot('Back'));
    });

    testWidgets('öğrenci ekranlarındaki etiketlerde "çift dokun" yok', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(
        tester,
        location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
        studentSignedIn: true,
      );
      for (final location in [
        AppRoutes.home,
        AppRoutes.studentSignIn,
        AppRoutes.routeFoundFor('n04'),
        AppRoutes.navigate('n01', 'n04', 'erisilebilir'),
        AppRoutes.help,
        AppRoutes.quickReport,
      ]) {
        if (location != AppRoutes.home) await goTo(tester, location);
        for (final label in readingOrder(tester)) {
          expect(label.toLowerCase(), isNot(contains('çift dokun')));
          expect(label, isNot(contains('Dismiss')));
        }
      }
      semantics.dispose();
    });
  });

  group('En büyük yazı (uygulama %150, sistem %200)', () {
    Future<void> biggest(WidgetTester tester) => pumpApp(
      tester,
      size: const Size(360, 760),
      systemTextScale: 2,
      prefs: {'textScale': 1.5},
      location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
    );

    /// "Yardım İste" kaydırmadan ekranda tamamen görünür.
    void expectHelpOnScreen(WidgetTester tester) {
      final rect = tester.getRect(find.text('Yardım İste').last);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(760));
    }

    testWidgets('ana ekranda Yardım İste kaydırmadan görünür', (tester) async {
      await biggest(tester);
      expectHelpOnScreen(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('navigasyonda Yardım İste kaydırmadan görünür', (tester) async {
      await biggest(tester);
      await goTo(tester, AppRoutes.navigate('n01', 'n04', 'erisilebilir'));
      expectHelpOnScreen(tester);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Listeden Hedef Seç mikrofonsuz hedef listesini açar', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(400, 1000));
    await tester.tap(find.text('Listeden Hedef Seç'));
    await tester.pumpAndSettle();
    expect(find.text('Nereye gitmek istiyorsun?'), findsOneWidget);
    expect(find.text('Bina girişleri'), findsOneWidget);
  });

  testWidgets('hedef listesi: önce başlık okunur, klavye kendiliğinden '
      'açılmaz; arama etiketi "Hedef adı yazarak ara"', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, size: const Size(400, 1000));
    await tester.tap(find.text('Listeden Hedef Seç'));
    await tester.pumpAndSettle();
    final order = readingOrder(tester);
    expect(order[1], 'Nereye gitmek istiyorsun?', reason: order.join(' | '));
    expect(find.text('Hedef adı yazarak ara'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.autofocus, isFalse);
    expect(field.focusNode?.hasFocus ?? false, isFalse);
    semantics.dispose();
  });

  group('Ana ekranda Ayarlar en son okunur', () {
    for (final (name, systemScale, inApp) in [
      ('normal yazı', 1.0, 1.0),
      ('en büyük yazı', 2.0, 1.5),
    ]) {
      testWidgets(name, (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpApp(
          tester,
          size: const Size(360, 760),
          systemTextScale: systemScale,
          prefs: {'textScale': inApp},
          location: SimulatedLocationService(initialFix: fixAt(atMainGate)),
        );
        final order = readingOrder(tester);
        expect(
          order.last,
          StudentHomeLabels.settings,
          reason: order.join(' | '),
        );
        for (final label in [
          StudentHomeLabels.where,
          StudentHomeLabels.pickFromList,
          StudentHomeLabels.whereAmI,
          StudentHomeLabels.help,
          StudentHomeLabels.report,
        ]) {
          expect(order, contains(label));
        }
        semantics.dispose();
      });
    }
  });
}
