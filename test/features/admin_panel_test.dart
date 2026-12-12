import 'package:engelsiz_kampus/backend/admin/demo_samples.dart';
import 'package:engelsiz_kampus/backend/auth/access_policy.dart';
import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/backend/models/help_request.dart';
import 'package:engelsiz_kampus/backend/models/obstacle_report.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/core/widgets/accessible_dialog.dart';
import 'package:engelsiz_kampus/features/account/access_denied_view.dart';
import 'package:engelsiz_kampus/features/admin/admin_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

Future<void> tapInDialog(WidgetTester tester, String text) async {
  final button = find.descendant(
    of: find.byType(AccessibleDialog),
    matching: find.text(text),
  );
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

const unansweredId = '${demoSamplePrefix}t1';

Future<ProviderContainer> openAdmin(WidgetTester tester) async {
  await pumpApp(tester, size: const Size(400, 3200), role: UserRole.admin);
  await goTo(tester, AppRoutes.admin);
  return containerOf(tester);
}

void main() {
  group('Yetki', () {
    for (final role in [UserRole.user, UserRole.volunteer]) {
      testWidgets('${role.label} yönetici paneline giremez, örnek veri '
          'yüklenmez', (tester) async {
        await pumpApp(tester, size: const Size(400, 1000), role: role);
        await goTo(tester, AppRoutes.admin);
        expect(find.byType(AccessDeniedView), findsOneWidget);
        expect(find.widgetWithText(Tab, 'Talepler'), findsNothing);
        expect(find.text('İlgileniyorum'), findsNothing);
        expect(
          containerOf(tester).read(localBackendProvider).helpRequests.values,
          isEmpty,
        );
      });
    }

    testWidgets('kurum maili olsa da yönetici rolü yoksa giremez', (
      tester,
    ) async {
      await pumpApp(
        tester,
        overrides: [
          authServiceProvider.overrideWithValue(
            FixedUserAuthService(
              const AppUser(
                uid: 'p',
                role: UserRole.user,
                isAnonymous: false,
                email: 'personel@kastamonu.edu.tr',
                emailVerified: true,
              ),
            ),
          ),
        ],
      );
      await goTo(tester, AppRoutes.admin);
      expect(
        find.text(accessDenialText(Panel.admin, AccessDenial.noRole)),
        findsOneWidget,
      );
      expect(find.text('Cevapsız yardım talepleri'), findsNothing);
    });
  });

  testWidgets('Özet: dört kart; cevapsız talep renk ve "ACİL" yazısıyla öne '
      'çıkar; Demo belirtilir', (tester) async {
    await openAdmin(tester);
    expect(
      find.textContaining('Demo: örnek verilerle çalışır'),
      findsOneWidget,
    );
    for (final title in [
      'Cevapsız yardım talepleri',
      'Bekleyen engel bildirimleri',
      'Müsait gönüllü',
      'Kapalı güzergâhlar',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(find.text('ACİL'), findsOneWidget);
    expect(
      find.text('Acil: 1 talep birime düştü, hiçbir gönüllü kabul etmedi.'),
      findsOneWidget,
    );
    expect(find.text('2 bildirim onay ya da ret bekliyor.'), findsOneWidget);
    expect(find.text('1 yol parçası rotalarda kullanılmıyor.'), findsOneWidget);
    // Karta dokununca ilgili sekme açılır.
    await tapText(tester, 'Cevapsız yardım talepleri');
    expect(find.text('Birime düşen (cevapsız)'), findsOneWidget);
  });

  testWidgets('Talepler: dört liste; "İlgileniyorum" talebi üstlenir ve '
      'personel kaydedilir; personel yardımı tamamlar', (tester) async {
    final c = await openAdmin(tester);
    await openAdminTab(tester, 'Talepler');
    for (final header in [
      'Birime düşen (cevapsız)',
      'Bekleyen',
      'Kabul edilen',
      'Tamamlanan (son 30 gün)',
    ]) {
      expect(find.text(header), findsOneWidget, reason: header);
    }
    expect(
      find.text('Yaklaşık konum: Mühendislik Fakültesi yakını'),
      findsOneWidget,
    );
    expect(find.text('6 dakikadır bekliyor'), findsOneWidget);
    expect(find.text('Demo örnek'), findsWidgets);

    await tapText(tester, 'İlgileniyorum');
    final claimed = c.read(localBackendProvider).helpRequests[unansweredId]!;
    expect(claimed.status, HelpStatus.accepted);
    expect(claimed.acceptedBy, 'demo-yonetici');
    expect(claimed.claimedByStaff, isTrue);
    expect(find.textContaining('Talebi üstlendin'), findsOneWidget);
    expect(find.text('Birime düşen talep yok.'), findsOneWidget);
    expect(
      find.text('Sen ilgileniyorsun (Engelli Öğrenci Birimi).'),
      findsOneWidget,
    );

    await tapText(tester, 'Yardım tamamlandı');
    expect(
      c.read(localBackendProvider).helpRequests[unansweredId]!.status,
      HelpStatus.completed,
    );
    // Özet kartı artık acil değil.
    await openAdminTab(tester, 'Özet');
    expect(find.text('ACİL'), findsNothing);
    expect(find.text('Birime düşen talep yok.'), findsWidgets);
  });

  testWidgets('Bildirimler: tarih, kategori, konum; onayda açıklama, bitiş '
      'tarihi ve onaylayan kaydedilir', (tester) async {
    final c = await openAdmin(tester);
    await openAdminTab(tester, 'Bildirimler');
    expect(find.text(ReportCategory.excavation.label), findsOneWidget);
    expect(find.textContaining('Tarih: '), findsNWidgets(2));
    expect(find.text('Yol: Merkez Meydan – Rampa Başı'), findsOneWidget);
    // Yol parçası olmayan bildirim: en yakın kampüs noktası.
    expect(find.textContaining('Konum: Otobüs Durağı yakını'), findsOneWidget);

    await tapText(tester, 'Onayla');
    expect(find.text('Bildirimi onayla'), findsOneWidget);
    await tapText(tester, '7 gün');
    await tester.enterText(
      find.widgetWithText(TextField, 'Kısa açıklama (isteğe bağlı)'),
      'Kazı bir hafta sürecek.',
    );
    await tapInDialog(tester, 'Onayla');

    // En eski bildirim önce: kaldırıma park etmiş araç (b2).
    final approved = c
        .read(localBackendProvider)
        .reports['${demoSamplePrefix}b2']!;
    expect(approved.status, ReportStatus.approved);
    expect(approved.reviewedBy, 'demo-yonetici');
    expect(approved.reviewerName, 'Demo yönetici');
    expect(approved.reviewNote, 'Kazı bir hafta sürecek.');
    expect(approved.expiresAt!.difference(approved.reviewedAt!).inDays, 7);
    expect(find.text('Açıklama: Kazı bir hafta sürecek.'), findsOneWidget);
    expect(find.textContaining('Karar veren: Demo yönetici'), findsWidgets);
    // Yol parçası olmayan bildirim yolu kapatmaz.
    expect(c.read(closedEdgeIdsProvider), {'e12'});
  });

  testWidgets('Bildirimler: takvimden bitiş tarihi; ret açıklamasıyla '
      'kaydedilir', (tester) async {
    final c = await openAdmin(tester);
    await openAdminTab(tester, 'Bildirimler');
    // Takvim: varsayılan seçili gün yarın; "Seç" ile o günün sonuna kadar.
    await tapText(tester, 'Onayla');
    await tapText(tester, 'Takvimden bitiş tarihi seç');
    await tapText(tester, 'Seç');
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    expect(find.textContaining('Seçilen tarih: '), findsOneWidget);
    await tapInDialog(tester, 'Onayla');
    final approved = c
        .read(localBackendProvider)
        .reports['${demoSamplePrefix}b2']!;
    expect(approved.expiresAt!.day, tomorrow.day);
    expect(approved.expiresAt!.hour, 23);

    await tapText(tester, 'Reddet');
    await tester.enterText(
      find.widgetWithText(TextField, 'Kısa açıklama (isteğe bağlı)'),
      'Kazı bitti.',
    );
    await tapInDialog(tester, 'Reddet');
    final rejected = c
        .read(localBackendProvider)
        .reports['${demoSamplePrefix}b1']!;
    expect(rejected.status, ReportStatus.rejected);
    expect(rejected.reviewedBy, 'demo-yonetici');
    expect(rejected.reviewNote, 'Kazı bitti.');
    expect(find.text('Bekleyen bildirim yok.'), findsOneWidget);
  });

  testWidgets('Gönüllüler: doğrulama, müsaitlik, tamamlanan yardım; pasife '
      'alınan gönüllü panele giremez', (tester) async {
    final c = await openAdmin(tester);
    await openAdminTab(tester, 'Gönüllüler');
    expect(find.text('Ayşe K. (örnek)'), findsOneWidget);
    expect(
      find.text('Mail doğrulanmadı: gönüllü panele giremez.'),
      findsOneWidget,
    );
    // Ayşe (demo-sim-1) örnek verilerde bir yardımı tamamladı.
    expect(find.text('Tamamlanan yardım (son 30 gün): 1'), findsNWidgets(2));
    expect(find.text('Şu an müsait.'), findsWidgets);

    await tapText(tester, 'Pasife al');
    expect(find.text('Ayşe K. (örnek) pasife alınsın mı?'), findsOneWidget);
    await tapInDialog(tester, 'Pasife al');
    expect(find.text('Ayşe K. (örnek) pasife alındı.'), findsOneWidget);
    expect(find.text('Yeniden etkinleştir'), findsOneWidget);
    final available = {
      for (final v in await c.read(authServiceProvider).availableVolunteers())
        v.uid,
    };
    expect(available, isNot(contains('demo-sim-1')));

    // Demo gönüllü hesabı pasife alınınca panele giremez.
    final demoCard = find.descendant(
      of: find.ancestor(
        of: find.text('Demo gönüllü'),
        matching: find.byType(Card),
      ),
      matching: find.text('Pasife al'),
    );
    await tester.ensureVisible(demoCard);
    await tester.pumpAndSettle();
    await tester.tap(demoCard);
    await tester.pumpAndSettle();
    await tapInDialog(tester, 'Pasife al');
    await signInDemo(tester, UserRole.volunteer);
    await goTo(tester, AppRoutes.volunteer);
    expect(
      find.text(accessDenialText(Panel.volunteer, AccessDenial.suspended)),
      findsOneWidget,
    );
    expect(find.text('Müsaitim'), findsNothing);
  });

  testWidgets('demo örnek verisi kapatılınca panel boş başlar', (tester) async {
    await pumpApp(
      tester,
      size: const Size(400, 1200),
      role: UserRole.admin,
      overrides: [demoAdminSamplesProvider.overrideWithValue(false)],
    );
    await goTo(tester, AppRoutes.admin);
    expect(find.text('Birime düşen talep yok.'), findsOneWidget);
    expect(find.text('ACİL'), findsNothing);
  });
}
