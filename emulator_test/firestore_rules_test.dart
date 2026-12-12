// firestore.rules testleri: Firebase Emulator'e karşı çalışır.
//
// Çalıştırmak (README "Kuralları test etme"):
//   firebase emulators:exec --only firestore --project demo-engelsiz-kampus "flutter test emulator_test"
//
// Emulator açık değilse testler atlanır. Node.js gerekmez: emulator'ün REST
// arayüzü kullanılır ve emulator'ün kabul ettiği imzasız test jetonlarıyla
// farklı kullanıcılar taklit edilir.
@Tags(['emulator'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const projectId = String.fromEnvironment('FIREBASE_PROJECT',
    defaultValue: 'demo-engelsiz-kampus');

final emulatorHost =
    Platform.environment['FIRESTORE_EMULATOR_HOST'] ?? '127.0.0.1:8080';

String get _base =>
    'http://$emulatorHost/v1/projects/$projectId/databases/(default)/documents';

/// Emulator'ün kabul ettiği imzasız kimlik jetonu.
String fakeToken(
  String uid, {
  bool anonymous = true,
  String? email,
  bool verified = false,
}) {
  String b64(Map<String, Object?> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return '${b64({'alg': 'none', 'kid': 'fakekid', 'typ': 'JWT'})}.'
      '${b64({
        'iss': 'https://securetoken.google.com/$projectId',
        'aud': projectId,
        'iat': now,
        'exp': now + 3600,
        'auth_time': now,
        'sub': uid,
        'user_id': uid,
        'email': ?email,
        if (email != null) 'email_verified': verified,
        'firebase': {
          'sign_in_provider': anonymous ? 'anonymous' : 'password',
          'identities': <String, Object?>{},
        },
      })}.';
}

Map<String, Object?> encodeValue(Object? v) => switch (v) {
      null => {'nullValue': null},
      bool b => {'booleanValue': b},
      int i => {'integerValue': '$i'},
      double d => {'doubleValue': d},
      String s => {'stringValue': s},
      DateTime t => {'timestampValue': t.toUtc().toIso8601String()},
      List<Object?> l => {
          'arrayValue': {'values': l.map(encodeValue).toList()}
        },
      Map<String, Object?> m => {
          'mapValue': {'fields': encodeFields(m)}
        },
      _ => throw ArgumentError('Desteklenmeyen değer: $v'),
    };

Map<String, Object?> encodeFields(Map<String, Object?> m) =>
    {for (final e in m.entries) e.key: encodeValue(e.value)};

/// Emulator'e belirli bir kullanıcı adına istek atar.
class Client {
  /// null: oturumsuz; 'owner': kuralları atlayan yönetici erişimi (kurulum).
  final String? token;

  Client(this.token);

  factory Client.as(
    String uid, {
    bool anonymous = true,
    String? email,
    bool verified = false,
  }) =>
      Client(fakeToken(uid,
          anonymous: anonymous, email: email, verified: verified));

  static final owner = Client('owner');

  static final _http = HttpClient();

  Future<int> _send(String method, String url, [Object? body]) async {
    final request = await _http.openUrl(method, Uri.parse(url));
    if (token != null) {
      request.headers.set('Authorization', 'Bearer $token');
    }
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  }

  /// Yeni belge (kurallarda "create").
  Future<int> create(String path, Map<String, Object?> data) {
    final i = path.lastIndexOf('/');
    return _send(
        'POST',
        '$_base/${path.substring(0, i)}?documentId=${path.substring(i + 1)}',
        {'fields': encodeFields(data)});
  }

  /// Var olan belgede yalnızca verilen alanları değiştirir ("update").
  Future<int> update(String path, Map<String, Object?> data) {
    final mask = data.keys.map((k) => 'updateMask.fieldPaths=$k').join('&');
    return _send('PATCH', '$_base/$path?$mask&currentDocument.exists=true',
        {'fields': encodeFields(data)});
  }

  Future<int> get(String path) => _send('GET', '$_base/$path');

  Future<int> delete(String path) => _send('DELETE', '$_base/$path');

  /// Toplu yazma: [updates] belge yolu -> alanlar (birleştirerek yazar).
  Future<int> commit(Map<String, Map<String, Object?>> updates) {
    final root = 'projects/$projectId/databases/(default)/documents';
    return _send('POST', '$_base:commit', {
      'writes': [
        for (final MapEntry(key: path, value: fields) in updates.entries)
          {
            'update': {'name': '$root/$path', 'fields': encodeFields(fields)},
            'updateMask': {'fieldPaths': fields.keys.toList()},
          },
      ],
    });
  }

  /// collection içinde field == value sorgusu.
  Future<int> queryEquals(String collection, String field, Object? value) =>
      _send('POST', '$_base:runQuery', {
        'structuredQuery': {
          'from': [
            {'collectionId': collection}
          ],
          'where': {
            'fieldFilter': {
              'field': {'fieldPath': field},
              'op': 'EQUAL',
              'value': encodeValue(value),
            }
          },
        }
      });
}

const allowed = 200;
const denied = 403;

Future<bool> emulatorRunning() async {
  try {
    final socket = await Socket.connect(
        emulatorHost.split(':').first, int.parse(emulatorHost.split(':').last),
        timeout: const Duration(seconds: 2));
    socket.destroy();
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> clearDatabase() async {
  final request = await HttpClient().deleteUrl(Uri.parse(
      'http://$emulatorHost/emulator/v1/projects/$projectId/databases/(default)/documents'));
  await (await request.close()).drain<void>();
}

final now = DateTime.now();

Map<String, Object?> userDoc(String role) =>
    {'role': role, 'isAvailable': false, 'createdAt': now, 'updatedAt': now};

Map<String, Object?> reportDoc(String reporter) => {
      'reporterUid': reporter,
      'category': 'roadClosure',
      'description': 'Yol kazı nedeniyle kapalı',
      'latitude': 39.9012,
      'longitude': 32.8604,
      'accuracyMeters': 6.0,
      'edgeId': 'e04',
      'edgeLabel': 'Merkez Meydan – Rampa Başı',
      'distanceToEdgeMeters': 3.0,
      'status': 'pending',
      'createdAt': now,
    };

Map<String, Object?> helpDoc(String requester,
        {String status = 'open', String? acceptedBy, String type = 'guidance'}) =>
    {
      'requesterUid': requester,
      'type': type,
      'note': null,
      'status': status,
      'areaLabel': 'Merkez Meydan civarı',
      'approxLatitude': 39.901,
      'approxLongitude': 32.861,
      'createdAt': now,
      'acceptedBy': acceptedBy,
    };

Map<String, Object?> locationDoc(String requester, String volunteer) => {
      'requesterUid': requester,
      'volunteerUid': volunteer,
      'latitude': 39.90123,
      'longitude': 32.86045,
      'accuracyMeters': 5.0,
      'updatedAt': now,
    };

Future<void> main() async {
  final running = await emulatorRunning();
  final skip = running
      ? null
      : 'Firestore Emulator çalışmıyor ($emulatorHost). README: '
          '"firebase emulators:exec --only firestore ..." ile çalıştırın.';

  final anon = Client.as('anon1');
  final other = Client.as('anon2');
  // Gönüllü: öğrenci maili + doğrulanmış; yönetici: kurum maili +
  // doğrulanmış. Yardım isteyen öğrenci: öğrenci maili (doğrulama gerekmez).
  final volunteer = Client.as('vol1',
      anonymous: false, email: 'vol1@ogr.kastamonu.edu.tr', verified: true);
  final volunteer2 = Client.as('vol2',
      anonymous: false, email: 'vol2@ogr.kastamonu.edu.tr', verified: true);
  final admin = Client.as('admin1',
      anonymous: false, email: 'admin1@kastamonu.edu.tr', verified: true);
  final student = Client.as('stu1',
      anonymous: false, email: '123456789@ogr.kastamonu.edu.tr');

  setUp(() async {
    if (!running) return;
    await clearDatabase();
    await Client.owner.create('users/vol1', userDoc('volunteer'));
    await Client.owner.create('users/vol2', userDoc('volunteer'));
    await Client.owner.create('users/admin1', userDoc('admin'));
  });

  group('users: rol alanı', skip: skip, () {
    test('anonim kullanıcı kendi belgesini yalnızca "user" rolüyle açar',
        () async {
      expect(await anon.create('users/anon1', userDoc('admin')), denied);
      expect(await anon.create('users/anon1', userDoc('volunteer')), denied);
      expect(await anon.create('users/anon1', userDoc('user')), allowed);
    });

    test('anonim kullanıcı rolünü değiştiremez', () async {
      await anon.create('users/anon1', userDoc('user'));
      expect(await anon.update('users/anon1', {'role': 'admin'}), denied);
      expect(await anon.update('users/anon1', {'role': 'volunteer'}), denied);
      // Rol dışındaki izinli alanlar değişebilir.
      expect(await anon.update('users/anon1', {'isAvailable': true}), allowed);
    });

    test('yönetici bile istemciden rol değiştiremez', () async {
      await anon.create('users/anon1', userDoc('user'));
      expect(await admin.update('users/anon1', {'role': 'volunteer'}), denied);
      expect(await admin.update('users/admin1', {'role': 'user'}), denied);
    });

    test('başkasının kullanıcı belgesi okunamaz ve yazılamaz', () async {
      await anon.create('users/anon1', userDoc('user'));
      expect(await other.get('users/anon1'), denied);
      expect(await other.update('users/anon1', {'isAvailable': true}), denied);
      expect(await admin.get('users/anon1'), allowed);
    });
  });

  group('volunteer_presence: müsait gönüllü sayacı', skip: skip, () {
    Map<String, Object?> presence(bool available) =>
        {'available': available, 'updatedAt': now};

    test('gönüllü yalnızca kendi müsaitlik belgesini yazar', () async {
      expect(await volunteer.create('volunteer_presence/vol1', presence(true)),
          allowed);
      expect(await volunteer.create('volunteer_presence/vol2', presence(true)),
          denied);
      expect(await volunteer.update('volunteer_presence/vol1',
          {'available': false}), allowed);
    });

    test('standart kullanıcı müsaitlik yazamaz; yardım isteyebilen öğrenci '
        'okuyabilir, anonim kullanıcı okuyamaz (yaklaşık konum içerir)',
        () async {
      expect(await anon.create('volunteer_presence/anon1', presence(true)),
          denied);
      await volunteer.create('volunteer_presence/vol1', presence(true));
      expect(await student.queryEquals('volunteer_presence', 'available', true),
          allowed);
      expect(await anon.queryEquals('volunteer_presence', 'available', true),
          denied);
    });

    test('belgeye kişisel bilgi eklenemez', () async {
      expect(
          await volunteer.create('volunteer_presence/vol1',
              {...presence(true), 'displayName': 'Ayşe'}),
          denied);
    });
  });

  group('reports: engel bildirimi', skip: skip, () {
    test('kullanıcı yalnızca "pending" bildirim oluşturabilir', () async {
      expect(await anon.create('reports/r1', reportDoc('anon1')), allowed);
      expect(
          await anon.create(
              'reports/r2', {...reportDoc('anon1'), 'status': 'approved'}),
          denied);
      // Başkası adına bildirim yapılamaz.
      expect(await anon.create('reports/r3', reportDoc('anon2')), denied);
    });

    test('standart kullanıcı bildirimi onaylayamaz', () async {
      await anon.create('reports/r1', reportDoc('anon1'));
      expect(
          await anon.update('reports/r1',
              {'status': 'approved', 'reviewedBy': 'anon1', 'reviewedAt': now}),
          denied);
      expect(
          await other.update('reports/r1',
              {'status': 'approved', 'reviewedBy': 'anon2', 'reviewedAt': now}),
          denied);
      // Gönüllü de onaylayamaz.
      expect(
          await volunteer.update('reports/r1',
              {'status': 'approved', 'reviewedBy': 'vol1', 'reviewedAt': now}),
          denied);
    });

    test('standart kullanıcı active_obstacles yazamaz', () async {
      expect(
          await anon.create('active_obstacles/x', {
            'edgeId': 'e04',
            'category': 'roadClosure',
            'approvedBy': 'anon1',
            'createdAt': now,
            'expiresAt': now.add(const Duration(days: 3)),
            'active': true,
          }),
          denied);
    });

    test('yönetici onaylar ve engeli aynı toplu yazmada active_obstacles\'a '
        'yazar', () async {
      await anon.create('reports/r1', reportDoc('anon1'));
      final expires = now.add(const Duration(days: 3));
      expect(
          await admin.commit({
            'reports/r1': {
              'status': 'approved',
              'reviewedBy': 'admin1',
              'reviewedAt': now,
              'expiresAt': expires,
              'closesEdge': true,
            },
            'active_obstacles/r1': {
              'edgeId': 'e04',
              'category': 'roadClosure',
              'edgeLabel': 'Merkez Meydan – Rampa Başı',
              'approvedBy': 'admin1',
              'createdAt': now,
              'expiresAt': expires,
              'active': true,
            },
          }),
          allowed);
      // Herkes onaylı engelleri okuyabilir.
      expect(await anon.get('active_obstacles/r1'), allowed);
    });

    test('kullanıcı kendi bildirimini okur, başkasınınkini okuyamaz',
        () async {
      await anon.create('reports/r1', reportDoc('anon1'));
      expect(await anon.get('reports/r1'), allowed);
      expect(await other.get('reports/r1'), denied);
    });
  });

  group('giriş: mail uzantısı, doğrulama ve rol', skip: skip, () {
    test('yardım talebi yalnızca öğrenci maili ile açılır', () async {
      expect(await anon.create('help_requests/h1', helpDoc('anon1')), denied);
      final gmail = Client.as('g1',
          anonymous: false, email: 'g1@gmail.com', verified: true);
      expect(await gmail.create('help_requests/h1', helpDoc('g1')), denied);
      final fake = Client.as('f1',
          anonymous: false,
          email: 'f1@ogr.kastamonu.edu.tr.evil.com',
          verified: true);
      expect(await fake.create('help_requests/h1', helpDoc('f1')), denied);
      // Büyük harfli mail de öğrenci mailidir.
      final upper = Client.as('u1',
          anonymous: false, email: 'U1@OGR.KASTAMONU.EDU.TR');
      expect(await upper.create('help_requests/h1', helpDoc('u1')), allowed);
    });

    test('maili doğrulanmamış gönüllü talepleri göremez, müsait olamaz',
        () async {
      await Client.owner.create('users/vol3', userDoc('volunteer'));
      final unverified = Client.as('vol3',
          anonymous: false, email: 'vol3@ogr.kastamonu.edu.tr');
      expect(await unverified.queryEquals('help_requests', 'status', 'open'),
          denied);
      expect(
          await unverified.create('volunteer_presence/vol3',
              {'available': true, 'updatedAt': now}),
          denied);
    });

    test('öğrenci maili olmayan gönüllü rolü işe yaramaz', () async {
      await Client.owner.create('users/vol4', userDoc('volunteer'));
      final staffVolunteer = Client.as('vol4',
          anonymous: false, email: 'vol4@kastamonu.edu.tr', verified: true);
      expect(
          await staffVolunteer.queryEquals('help_requests', 'status', 'open'),
          denied);
    });

    test('yönetici için uzantı yetmez: rol ve doğrulama da gerekir', () async {
      await student.create('reports/r1', reportDoc('stu1'));
      final decision = {
        'status': 'rejected',
        'reviewedBy': '',
        'reviewedAt': now,
      };
      // Rolü olmayan personel.
      final staffNoRole = Client.as('st1',
          anonymous: false, email: 'st1@kastamonu.edu.tr', verified: true);
      expect(
          await staffNoRole
              .update('reports/r1', {...decision, 'reviewedBy': 'st1'}),
          denied);
      // Öğrenci mailli "admin".
      await Client.owner.create('users/adm2', userDoc('admin'));
      final studentAdmin = Client.as('adm2',
          anonymous: false, email: 'adm2@ogr.kastamonu.edu.tr', verified: true);
      expect(
          await studentAdmin
              .update('reports/r1', {...decision, 'reviewedBy': 'adm2'}),
          denied);
      // Maili doğrulanmamış yönetici.
      await Client.owner.create('users/adm3', userDoc('admin'));
      final unverifiedAdmin = Client.as('adm3',
          anonymous: false, email: 'adm3@kastamonu.edu.tr');
      expect(
          await unverifiedAdmin
              .update('reports/r1', {...decision, 'reviewedBy': 'adm3'}),
          denied);
      // Tam yetkili yönetici.
      expect(
          await admin
              .update('reports/r1', {...decision, 'reviewedBy': 'admin1'}),
          allowed);
    });
  });

  group('help_requests: gönüllü desteği', skip: skip, () {
    test('gönüllü açık talepleri listeler, standart kullanıcı listeleyemez',
        () async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      expect(await volunteer.queryEquals('help_requests', 'status', 'open'),
          allowed);
      expect(
          await other.queryEquals('help_requests', 'status', 'open'), denied);
    });

    test('iki gönüllü aynı talebi kabul edemez', () async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      final accept1 = {
        'status': 'accepted',
        'acceptedBy': 'vol1',
        'acceptedAt': now
      };
      expect(await volunteer.update('help_requests/h1', accept1), allowed);
      expect(
          await volunteer2.update('help_requests/h1',
              {'status': 'accepted', 'acceptedBy': 'vol2', 'acceptedAt': now}),
          denied);
    });

    test('"Kayboldum" (lost) türünde talep açılabilir', () async {
      expect(
          await student.create('help_requests/h1', helpDoc('stu1', type: 'lost')),
          allowed);
      expect(
          await student.create(
              'help_requests/h2', helpDoc('stu1', type: 'uydurma')),
          denied);
    });

    test('gönüllü kabul ederken yalnızca adını ve tahmini süreyi ekler',
        () async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      expect(
          await volunteer.update('help_requests/h1', {
            'status': 'accepted',
            'acceptedBy': 'vol1',
            'acceptedAt': now,
            'volunteerName': 'Ayşe',
            'etaMinutes': 3,
          }),
          allowed);
    });

    test('kabulde süre sınır dışıysa ya da başka alan eklenirse reddedilir',
        () async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      Map<String, Object?> accept(Map<String, Object?> extra) => {
            'status': 'accepted',
            'acceptedBy': 'vol1',
            'acceptedAt': now,
            ...extra,
          };
      expect(await volunteer.update('help_requests/h1', accept({'etaMinutes': 0})),
          denied);
      expect(
          await volunteer.update('help_requests/h1', accept({'etaMinutes': 500})),
          denied);
      expect(
          await volunteer.update(
              'help_requests/h1', accept({'volunteerPhone': '555'})),
          denied);
      expect(
          await volunteer.update(
              'help_requests/h1', accept({'volunteerName': 'A' * 41})),
          denied);
    });

    test('standart kullanıcı talebi kabul edemez', () async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      expect(
          await other.update('help_requests/h1',
              {'status': 'accepted', 'acceptedBy': 'anon2', 'acceptedAt': now}),
          denied);
    });
  });

  group('help_locations: kesin konum', skip: skip, () {
    Future<void> acceptedRequest() async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      await volunteer.update('help_requests/h1',
          {'status': 'accepted', 'acceptedBy': 'vol1', 'acceptedAt': now});
    }

    test('kabul edilmeden konum yazılamaz', () async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      expect(await student.create('help_locations/h1', locationDoc('stu1', 'vol1')),
          denied);
    });

    test('yalnızca kabul eden gönüllüye açık konum yazılır', () async {
      await acceptedRequest();
      expect(await student.create('help_locations/h1', locationDoc('stu1', 'vol2')),
          denied);
      expect(await student.create('help_locations/h1', locationDoc('stu1', 'vol1')),
          allowed);
    });

    test('başkasının help_locations belgesi okunamaz', () async {
      await acceptedRequest();
      await student.create('help_locations/h1', locationDoc('stu1', 'vol1'));
      expect(await student.get('help_locations/h1'), allowed);
      expect(await volunteer.get('help_locations/h1'), allowed);
      expect(await other.get('help_locations/h1'), denied);
      expect(await volunteer2.get('help_locations/h1'), denied);
      expect(await Client(null).get('help_locations/h1'), denied);
    });

    test('yardım bitince iki taraf da konumu silebilir, başkası silemez',
        () async {
      await acceptedRequest();
      await student.create('help_locations/h1', locationDoc('stu1', 'vol1'));
      expect(await other.delete('help_locations/h1'), denied);
      expect(await volunteer.delete('help_locations/h1'), allowed);
    });
  });

  group('kademeli destek', skip: skip, () {
    Map<String, Object?> nearbyDoc(List<String> targets) => {
          ...helpDoc('stu1'),
          'stage': 'nearby',
          'targetUids': targets,
          'declinedBy': <String>[],
          'stageStartedAt': now,
        };
    final accept1 = {
      'status': 'accepted',
      'acceptedBy': 'vol1',
      'acceptedAt': now
    };

    test('iki gönüllü aynı anda kabul ederse yalnızca biri alır', () async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      final results = await Future.wait([
        volunteer.update('help_requests/h1', accept1),
        volunteer2.update('help_requests/h1',
            {'status': 'accepted', 'acceptedBy': 'vol2', 'acceptedAt': now}),
      ]);
      expect(results.where((r) => r == allowed), hasLength(1));
      expect(results.where((r) => r == denied), hasLength(1));
    });

    test('yakın aşamasında yalnızca sorulan gönüllü kabul eder', () async {
      expect(await student.create('help_requests/h1', nearbyDoc(['vol2'])),
          allowed);
      expect(await volunteer.update('help_requests/h1', accept1), denied);
      expect(
          await volunteer2.update('help_requests/h1',
              {'status': 'accepted', 'acceptedBy': 'vol2', 'acceptedAt': now}),
          allowed);
    });

    test('talep "müsait değilim" listesiyle açılamaz', () async {
      expect(
          await student.create('help_requests/h1',
              {...nearbyDoc(['vol1']), 'declinedBy': ['vol2']}),
          denied);
    });

    test('gönüllü yalnızca kendini "müsait değilim" listesine ekler; '
        'sonra kabul edemez', () async {
      await student.create('help_requests/h1', nearbyDoc(['vol1', 'vol2']));
      expect(
          await volunteer
              .update('help_requests/h1', {'declinedBy': ['vol2']}),
          denied);
      expect(
          await volunteer.update('help_requests/h1',
              {'declinedBy': ['vol1'], 'stage': 'all'}),
          denied);
      expect(
          await volunteer
              .update('help_requests/h1', {'declinedBy': ['vol1']}),
          allowed);
      expect(await volunteer.update('help_requests/h1', accept1), denied);
    });

    test('aşamayı yalnızca talep sahibi ilerletir', () async {
      await student.create('help_requests/h1', nearbyDoc(['vol2']));
      expect(
          await volunteer.update('help_requests/h1',
              {'stage': 'all', 'stageStartedAt': now}),
          denied);
      expect(
          await student.update('help_requests/h1',
              {'stage': 'all', 'stageStartedAt': now}),
          allowed);
      expect(
          await student.update('help_requests/h1', {
            'stage': 'staff',
            'stageStartedAt': now,
            'staffNotifiedAt': now,
          }),
          allowed);
      expect(
          await student.update('help_requests/h1',
              {'stage': 'uydurma', 'stageStartedAt': now}),
          denied);
    });

    test('müsait gönüllü konumunu anonim kullanıcı okuyamaz', () async {
      await volunteer.create('volunteer_presence/vol1', {
        'available': true,
        'updatedAt': now,
        'approxLatitude': 39.9010,
        'approxLongitude': 32.8605,
      });
      expect(await anon.get('volunteer_presence/vol1'), denied);
      expect(await student.get('volunteer_presence/vol1'), allowed);
    });
  });
}
