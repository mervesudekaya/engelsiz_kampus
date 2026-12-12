import 'package:engelsiz_kampus/backend/auth/access_policy.dart';
import 'package:engelsiz_kampus/backend/auth/auth_service.dart';
import 'package:engelsiz_kampus/backend/models/app_user.dart';
import 'package:flutter_test/flutter_test.dart';

AppUser user({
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

const student = '123456789@ogr.kastamonu.edu.tr';
const staff = 'ad.soyad@kastamonu.edu.tr';

void main() {
  group('Mail uzantısı', () {
    test('büyük/küçük harf ve boşluklara karşı güvenli', () {
      for (final email in [
        student,
        '  123456789@ogr.kastamonu.edu.tr  ',
        '123456789@OGR.KASTAMONU.EDU.TR',
        '123456789@Ogr.Kastamonu.Edu.Tr\n',
        '​123456789@ogr.kastamonu.edu.tr﻿',
        // Türkçe klavye: "İ" küçültülünce noktalı iki karakter olmamalı.
        'ALİ@OGR.KASTAMONU.EDU.TR',
      ]) {
        expect(isStudentEmail(email), isTrue, reason: email);
      }
      expect(isStaffEmail(' AD.SOYAD@KASTAMONU.EDU.TR '), isTrue);
    });

    test('benzer görünen sahte uzantılar geçmez', () {
      for (final email in [
        'x@ogr.kastamonu.edu.tr.evil.com',
        'x@evilogr.kastamonu.edu.tr',
        'x@ogr-kastamonu.edu.tr',
        'x@ogrxkastamonuxeduxtr',
        'x@gmail.com',
        '@ogr.kastamonu.edu.tr',
        'a b@ogr.kastamonu.edu.tr',
        'x@y@ogr.kastamonu.edu.tr',
        'ogr.kastamonu.edu.tr',
        '',
      ]) {
        expect(isStudentEmail(email), isFalse, reason: email);
      }
      expect(isStudentEmail(null), isFalse);
    });

    test(
      'öğrenci maili personel sayılmaz, personel maili öğrenci sayılmaz',
      () {
        expect(isStaffEmail(student), isFalse);
        expect(isStudentEmail(staff), isFalse);
        expect(isStaffEmail('x@sahtekastamonu.edu.tr'), isFalse);
        expect(isStaffEmail('x@kastamonu.edu.tr.com'), isFalse);
      },
    );

    test('hata mesajları sen hitabıyla, anlaşılır', () {
      expect(
        emailError('ali@gmail.com', AccountKind.student),
        AuthMessages.notStudentEmail,
      );
      expect(
        AuthMessages.notStudentEmail,
        startsWith('Bu mail Kastamonu Üniversitesi öğrenci maili değil'),
      );
      expect(
        emailError(student, AccountKind.staff),
        AuthMessages.notStaffEmail,
      );
      expect(emailError('   ', AccountKind.student), AuthMessages.emptyEmail);
      expect(emailError(student, AccountKind.student), isNull);
      expect(emailError(staff, AccountKind.any), isNull);
    });

    test('kimlik bilgileri ağa gitmeden denetlenir', () {
      expect(
        () => checkCredentials('a@gmail.com', 'x', kind: AccountKind.student),
        throwsA(isA<AuthFailure>()),
      );
      expect(
        () => checkCredentials(student, '', kind: AccountKind.student),
        throwsA(isA<AuthFailure>()),
      );
      expect(
        () => checkCredentials(
          student,
          '12345',
          kind: AccountKind.student,
          registering: true,
        ),
        throwsA(isA<AuthFailure>()),
      );
      checkCredentials(
        student,
        '123456',
        kind: AccountKind.student,
        registering: true,
      );
    });
  });

  group('Gönüllü paneli', () {
    test('öğrenci maili + doğrulanmış + volunteer rolü girer', () {
      expect(
        volunteerAccess(user(email: student, role: UserRole.volunteer)),
        isNull,
      );
    });

    test('yetkisiz hesaplar giremez, nedeni doğru', () {
      expect(volunteerAccess(null), AccessDenial.notSignedIn);
      expect(
        volunteerAccess(user(anonymous: true, role: UserRole.volunteer)),
        AccessDenial.notSignedIn,
      );
      expect(
        volunteerAccess(
          user(email: student, role: UserRole.volunteer, verified: false),
        ),
        AccessDenial.notVerified,
      );
      expect(
        volunteerAccess(user(email: staff, role: UserRole.volunteer)),
        AccessDenial.wrongDomain,
      );
      expect(
        volunteerAccess(user(email: 'x@gmail.com', role: UserRole.volunteer)),
        AccessDenial.wrongDomain,
      );
      expect(volunteerAccess(user(email: student)), AccessDenial.noRole);
    });

    test('tam yetkili yönetici gönüllü panelini de kullanır', () {
      expect(volunteerAccess(user(email: staff, role: UserRole.admin)), isNull);
    });
  });

  group('Yönetici paneli', () {
    test('kurum maili + doğrulanmış + admin rolü girer', () {
      expect(adminAccess(user(email: staff, role: UserRole.admin)), isNull);
    });

    test('yalnızca uzantı yetmez; rol ve doğrulama da gerekir', () {
      expect(adminAccess(user(email: staff)), AccessDenial.noRole);
      expect(
        adminAccess(user(email: staff, role: UserRole.volunteer)),
        AccessDenial.noRole,
      );
      expect(
        adminAccess(user(email: staff, role: UserRole.admin, verified: false)),
        AccessDenial.notVerified,
      );
      expect(
        adminAccess(user(email: student, role: UserRole.admin)),
        AccessDenial.wrongDomain,
      );
      expect(
        adminAccess(user(anonymous: true, role: UserRole.admin)),
        AccessDenial.notSignedIn,
      );
    });
  });

  group('Yardım İste', () {
    test('öğrenci maili ile giriş gerekir; doğrulama gerekmez', () {
      expect(canRequestHelp(null), isFalse);
      expect(canRequestHelp(user(anonymous: true)), isFalse);
      expect(canRequestHelp(user(email: 'x@gmail.com')), isFalse);
      expect(canRequestHelp(user(email: student, verified: false)), isTrue);
      expect(canRequestHelp(user(email: staff)), isFalse);
      expect(canRequestHelp(user(email: staff, role: UserRole.admin)), isTrue);
    });
  });

  group('Demo girişi', () {
    test('uzantı denetlenir, giriş simüle edilir', () async {
      final auth = DemoAuthService();
      await expectLater(
        auth.signInWithEmail('ali@gmail.com', 'x', kind: AccountKind.student),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.message,
            'message',
            AuthMessages.notStudentEmail,
          ),
        ),
      );
      expect(canRequestHelp(auth.currentUser), isFalse);
      await auth.signInWithEmail(
        ' 123456789@OGR.kastamonu.edu.tr ',
        'x',
        kind: AccountKind.student,
      );
      expect(auth.currentUser.email, student);
      expect(canRequestHelp(auth.currentUser), isTrue);
      // Öğrenci girişi gönüllü / yönetici yetkisi vermez.
      expect(canUseVolunteerPanel(auth.currentUser), isFalse);
      expect(canUseAdminPanel(auth.currentUser), isFalse);
    });

    test('demo gönüllü ve yönetici kurallara uyan hesaplardır', () {
      final auth = DemoAuthService()..switchRole(UserRole.volunteer);
      expect(canUseVolunteerPanel(auth.currentUser), isTrue);
      expect(canUseAdminPanel(auth.currentUser), isFalse);
      auth.switchRole(UserRole.admin);
      expect(canUseAdminPanel(auth.currentUser), isTrue);
    });
  });
}
