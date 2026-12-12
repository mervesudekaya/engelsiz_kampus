import 'package:engelsiz_kampus/backend/auth/access_policy.dart';
import 'package:engelsiz_kampus/backend/backend_providers.dart';
import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:engelsiz_kampus/core/router/app_routes.dart';
import 'package:engelsiz_kampus/core/widgets/app_bottom_nav.dart';
import 'package:engelsiz_kampus/features/account/access_denied_view.dart';
import 'package:engelsiz_kampus/features/account/student_sign_in_screen.dart';
import 'package:engelsiz_kampus/features/student/student_home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';
import '../helpers/semantics_helpers.dart';

const student = '123456789@ogr.kastamonu.edu.tr';
const staff = 'ad.soyad@kastamonu.edu.tr';

AppUser account({
  String? email,
  bool verified = true,
  UserRole role = UserRole.user,
  bool anonymous = false,
}) => AppUser(
  uid: 'u1',
  role: role,
  isAnonymous: anonymous,
  email: email,
  emailVerified: verified,
);

Future<void> pumpAs(WidgetTester tester, AppUser? user) => pumpApp(
  tester,
  size: const Size(400, 1000),
  overrides: [
    authServiceProvider.overrideWithValue(FixedUserAuthService(user)),
  ],
);

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

void main() {
  group('Girişsiz kullanım', () {
    testWidgets('uygulama açılınca doğrudan 5 düğmeli ana ekran gelir', (
      tester,
    ) async {
      await pumpApp(tester, size: const Size(400, 1100));
      expect(find.byType(StudentHomeScreen), findsOneWidget);
      expect(find.text(StudentSignInTexts.title), findsNothing);
    });

    testWidgets('Navigasyon, Neredeyim ve Engel Bildir giriş istemez', (
      tester,
    ) async {
      await pumpApp(tester, size: const Size(400, 1100));
      for (final location in [
        AppRoutes.voiceDestination,
        AppRoutes.pickTarget,
        AppRoutes.navigate('n01', 'n04', 'erisilebilir'),
        AppRoutes.whereAmI,
        AppRoutes.quickReport,
      ]) {
        await goTo(tester, location);
        expect(
          find.text(StudentSignInTexts.title),
          findsNothing,
          reason: location,
        );
        await goHome(tester);
      }
      await tapText(tester, 'Engel Bildir');
      expect(find.text('Hangi engelle karşılaştın?'), findsOneWidget);
    });
  });

  group('Yardım İste girişi', () {
    testWidgets('giriş yoksa önce sade giriş ekranı; giriş bitince yardım '
        'akışı açılır, geri ana ekrana döner', (tester) async {
      final semantics = tester.ensureSemantics();
      final announcements = <String>[];
      await pumpApp(
        tester,
        size: const Size(400, 1100),
        screenReaderOn: true,
        announcements: announcements,
      );
      await tapText(tester, 'Yardım İste');

      expect(find.text(StudentSignInTexts.title), findsOneWidget);
      expect(
        find.text('Demo: giriş simüle edilir.', findRichText: true),
        findsNothing,
      );
      expect(find.textContaining('Demo: giriş simüle edilir'), findsOneWidget);
      // Önce banner, sonra başlık; klavye kendiliğinden açılmaz.
      expect(readingOrder(tester)[1], StudentSignInTexts.title);
      expect(tester.testTextInput.isVisible, isFalse);

      // Yanlış uzantı: ekranda gösterilir ve sesli okunur.
      await tester.enterText(
        find.widgetWithText(TextField, StudentSignInTexts.emailLabel),
        'ali@gmail.com',
      );
      await tester.enterText(
        find.widgetWithText(TextField, StudentSignInTexts.passwordLabel),
        'sifre123',
      );
      await tapText(tester, StudentSignInTexts.signIn);
      expect(find.text(AuthMessages.notStudentEmail), findsOneWidget);
      expect(announcements.last, AuthMessages.notStudentEmail);
      expect(find.text('Ne tür yardım istiyorsun?'), findsNothing);

      // Personel maili de öğrenci maili sayılmaz.
      await tester.enterText(
        find.widgetWithText(TextField, StudentSignInTexts.emailLabel),
        staff,
      );
      await tapText(tester, StudentSignInTexts.signIn);
      expect(find.text(AuthMessages.notStudentEmail), findsOneWidget);
      expect(find.text('Ne tür yardım istiyorsun?'), findsNothing);

      // Büyük harf ve boşluklu doğru mail kabul edilir.
      await tester.enterText(
        find.widgetWithText(TextField, StudentSignInTexts.emailLabel),
        '  123456789@OGR.Kastamonu.edu.tr ',
      );
      await tapText(tester, StudentSignInTexts.signIn);
      expect(find.text('Ne tür yardım istiyorsun?'), findsOneWidget);
      expect(announcements.last, startsWith('Demo: giriş simüle edildi.'));

      // Giriş ekranı yığından çıktı: geri, ana ekrana döner.
      await tester.tap(find.text('Geri'));
      await tester.pumpAndSettle();
      expect(find.byType(StudentHomeScreen), findsOneWidget);

      // Giriş hatırlanır: ikinci kez doğrudan yardım akışı.
      await tapText(tester, 'Yardım İste');
      expect(find.text('Ne tür yardım istiyorsun?'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('kayıt: kısa şifre ve yanlış uzantı reddedilir', (
      tester,
    ) async {
      await pumpApp(tester, size: const Size(400, 1100));
      await goTo(tester, AppRoutes.studentSignIn);
      await tapText(tester, StudentSignInTexts.toRegister);
      expect(find.text(StudentSignInTexts.register), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, StudentSignInTexts.emailLabel),
        student,
      );
      await tester.enterText(
        find.widgetWithText(TextField, StudentSignInTexts.passwordLabel),
        '123',
      );
      await tapText(tester, StudentSignInTexts.register);
      expect(find.text(AuthMessages.shortPassword), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, StudentSignInTexts.emailLabel),
        staff,
      );
      await tester.enterText(
        find.widgetWithText(TextField, StudentSignInTexts.passwordLabel),
        '123456',
      );
      await tapText(tester, StudentSignInTexts.register);
      expect(find.text(AuthMessages.notStudentEmail), findsOneWidget);
    });
  });

  group('Yetkisiz kullanıcı gönüllü paneline giremez', () {
    final cases = <String, (AppUser?, AccessDenial)>{
      'oturum yok': (null, AccessDenial.notSignedIn),
      'anonim': (account(anonymous: true), AccessDenial.notSignedIn),
      'rolü olmayan öğrenci': (account(email: student), AccessDenial.noRole),
      'maili doğrulanmamış gönüllü': (
        account(email: student, role: UserRole.volunteer, verified: false),
        AccessDenial.notVerified,
      ),
      'öğrenci maili olmayan gönüllü': (
        account(email: 'x@gmail.com', role: UserRole.volunteer),
        AccessDenial.wrongDomain,
      ),
      'personel mailli gönüllü': (
        account(email: staff, role: UserRole.volunteer),
        AccessDenial.wrongDomain,
      ),
    };
    for (final MapEntry(key: name, value: (user, denial)) in cases.entries) {
      testWidgets(name, (tester) async {
        await pumpAs(tester, user);
        // Sekmeli gönüllü arayüzü de açılmaz.
        expect(find.byType(AppBottomNav), findsNothing);
        await goTo(tester, AppRoutes.volunteer);
        expect(find.byType(AccessDeniedView), findsOneWidget);
        expect(
          find.text(accessDenialText(Panel.volunteer, denial)),
          findsOneWidget,
        );
        expect(find.text('Müsaitim'), findsNothing);
      });
    }

    testWidgets('doğrulanmamış gönüllü doğrulama mailini yeniden alabilir', (
      tester,
    ) async {
      final auth = FixedUserAuthService(
        account(email: student, role: UserRole.volunteer, verified: false),
      );
      await pumpApp(
        tester,
        size: const Size(400, 1000),
        overrides: [authServiceProvider.overrideWithValue(auth)],
      );
      await goTo(tester, AppRoutes.volunteer);
      await tapText(tester, 'Doğrulama mailini yeniden gönder');
      expect(auth.verificationMails, 1);
      await tapText(tester, 'Doğruladım, kontrol et');
      expect(
        find.text('Mailin henüz doğrulanmamış görünüyor.'),
        findsOneWidget,
      );
      expect(find.text('Müsaitim'), findsNothing);
    });

    testWidgets('yetkili gönüllü paneli görür', (tester) async {
      await pumpAs(tester, account(email: student, role: UserRole.volunteer));
      await goTo(tester, AppRoutes.volunteer);
      expect(find.byType(AccessDeniedView), findsNothing);
      expect(find.text('Müsaitim'), findsOneWidget);
    });
  });

  group('Yetkisiz kullanıcı yönetici paneline giremez', () {
    final cases = <String, (AppUser?, AccessDenial)>{
      'oturum yok': (null, AccessDenial.notSignedIn),
      'anonim': (account(anonymous: true), AccessDenial.notSignedIn),
      'rolü olmayan personel (yalnızca uzantı)': (
        account(email: staff),
        AccessDenial.noRole,
      ),
      'gönüllü rolündeki personel': (
        account(email: staff, role: UserRole.volunteer),
        AccessDenial.noRole,
      ),
      'tam yetkili gönüllü': (
        account(email: student, role: UserRole.volunteer),
        AccessDenial.wrongDomain,
      ),
      'öğrenci mailli yönetici rolü': (
        account(email: student, role: UserRole.admin),
        AccessDenial.wrongDomain,
      ),
      'maili doğrulanmamış yönetici': (
        account(email: staff, role: UserRole.admin, verified: false),
        AccessDenial.notVerified,
      ),
    };
    for (final MapEntry(key: name, value: (user, denial)) in cases.entries) {
      testWidgets(name, (tester) async {
        await pumpAs(tester, user);
        await goTo(tester, AppRoutes.admin);
        expect(find.byType(AccessDeniedView), findsOneWidget);
        expect(
          find.text(accessDenialText(Panel.admin, denial)),
          findsOneWidget,
        );
        expect(find.text('Cevapsız yardım talepleri'), findsNothing);
        expect(find.text('Bekleyen bildirimler'), findsNothing);
      });
    }

    testWidgets('yetkili yönetici paneli görür', (tester) async {
      await pumpAs(tester, account(email: staff, role: UserRole.admin));
      await goTo(tester, AppRoutes.admin);
      expect(find.byType(AccessDeniedView), findsNothing);
      expect(find.text('Cevapsız yardım talepleri'), findsOneWidget);
    });
  });
}
