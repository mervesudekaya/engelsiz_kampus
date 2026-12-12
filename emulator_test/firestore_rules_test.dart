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

  /// Var olan belgede yalnızca verilen alanları değiştirir ("update");
  /// [remove]daki alanlar silinir.
  Future<int> update(String path, Map<String, Object?> data,
      {List<String> remove = const []}) {
    final mask = [...data.keys, ...remove]
        .map((k) => 'updateMask.fieldPaths=$k')
        .join('&');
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

  /// Birden çok koşullu sorgu: (alan, işlem, değer). İşlem: EQUAL, IN,
  /// ARRAY_CONTAINS. Kurallar sorgunun kendisini değerlendirir: kurala
  /// uymayan belgeler dönebilecek bir sorgu tümden reddedilir.
  Future<int> query(
          String collection, List<(String, String, Object?)> filters) =>
      _send('POST', '$_base:runQuery', {
        'structuredQuery': {
          'from': [
            {'collectionId': collection}
          ],
          'where': {
            'compositeFilter': {
              'op': 'AND',
              'filters': [
                for (final (field, op, value) in filters)
                  {
                    'fieldFilter': {
                      'field': {'fieldPath': field},
                      'op': op,
                      'value': encodeValue(value),
                    }
                  },
              ],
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
      'stage': 'all',
      'targetUids': <String>[],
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
    // Uygulamanın gönüllü için yaptığı iki sorgu (FirebaseHelpService.
    // watchOfferedTo).
    List<(String, String, Object?)> openForAll() => [
          ('status', 'EQUAL', 'open'),
          ('stage', 'IN', ['all', 'staff']),
        ];
    List<(String, String, Object?)> nearbyFor(String uid) => [
          ('status', 'EQUAL', 'open'),
          ('stage', 'EQUAL', 'nearby'),
          ('targetUids', 'ARRAY_CONTAINS', uid),
        ];

    test('gönüllü kendisine sorulan açık talepleri listeler, standart '
        'kullanıcı listeleyemez', () async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      expect(await volunteer.query('help_requests', openForAll()), allowed);
      expect(await volunteer.query('help_requests', nearbyFor('vol1')),
          allowed);
      expect(await other.query('help_requests', openForAll()), denied);
    });

    test('gönüllü başkasının talebini göremez: tüm açık talepler, '
        'başkasına sorulan yakın talep ve başkasının kabul ettiği talep '
        'kapalı', () async {
      await student.create('help_requests/h1', {
        ...helpDoc('stu1'),
        'stage': 'nearby',
        'targetUids': ['vol2'],
      });
      await student.create('help_requests/h2', helpDoc('stu1'));
      // Aşama koşulu olmayan geniş sorgu reddedilir.
      expect(await volunteer.queryEquals('help_requests', 'status', 'open'),
          denied);
      // Başkası adına yakın aşaması sorgusu reddedilir.
      expect(await volunteer.query('help_requests', nearbyFor('vol2')),
          denied);
      // Yalnızca vol2'ye sorulan talep vol1'e kapalı.
      expect(await volunteer.get('help_requests/h1'), denied);
      expect(await volunteer2.get('help_requests/h1'), allowed);
      // vol2 kabul edince talep vol1'e kapanır.
      expect(
          await volunteer2.update('help_requests/h2',
              {'status': 'accepted', 'acceptedBy': 'vol2', 'acceptedAt': now}),
          allowed);
      expect(await volunteer.get('help_requests/h2'), denied);
      expect(await volunteer2.get('help_requests/h2'), allowed);
      expect(
          await volunteer.query('help_requests', [
            ('acceptedBy', 'EQUAL', 'vol2'),
          ]),
          denied);
    });

    test('aşamasız talep açılamaz', () async {
      expect(
          await student.create(
              'help_requests/h1', {...helpDoc('stu1')}..remove('stage')),
          denied);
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

    test('yardım tamamlanınca ya da iptal edilince konum gönüllüden hemen '
        'gizlenir (belge silinmemiş olsa bile)', () async {
      for (final (id, closer, status) in [
        ('h1', student, 'completed'),
        ('h2', volunteer, 'completed'),
        ('h3', student, 'cancelled'),
      ]) {
        await student.create('help_requests/$id', helpDoc('stu1'));
        await volunteer.update('help_requests/$id',
            {'status': 'accepted', 'acceptedBy': 'vol1', 'acceptedAt': now});
        await student.create(
            'help_locations/$id', locationDoc('stu1', 'vol1'));
        expect(await volunteer.get('help_locations/$id'), allowed);
        expect(
            await closer.update(
                'help_requests/$id', {'status': status, 'closedAt': now}),
            allowed,
            reason: '$id $status');
        expect(await volunteer.get('help_locations/$id'), denied,
            reason: '$id $status');
        // Talep sahibi kendi konumunu görmeye (ve silmeye) devam eder.
        expect(await student.get('help_locations/$id'), allowed);
      }
    });
  });

  group('gönüllü: talebi bırakma ve ilerleme', skip: skip, () {
    final released = {
      'status': 'open',
      'acceptedBy': null,
      'declinedBy': ['vol1'],
    };
    const progressFields = [
      'acceptedAt',
      'volunteerName',
      'etaMinutes',
      'departedAt',
      'arrivedAt',
    ];

    Future<void> accepted() async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      await volunteer.update('help_requests/h1', {
        'status': 'accepted',
        'acceptedBy': 'vol1',
        'acceptedAt': now,
        'volunteerName': 'Ayşe',
        'etaMinutes': 3,
      });
    }

    test('kabul eden gönüllü talebi bırakır: talep sıraya döner, konum '
        'gizlenir ve aynı gönüllüye tekrar sorulmaz', () async {
      await accepted();
      await student.create('help_locations/h1', locationDoc('stu1', 'vol1'));
      expect(
          await volunteer.update('help_requests/h1', released,
              remove: progressFields),
          allowed);
      expect(await volunteer.get('help_locations/h1'), denied);
      expect(await volunteer.delete('help_locations/h1'), allowed);
      // Başka gönüllü artık kabul edebilir; bırakan edemez.
      expect(
          await volunteer.update('help_requests/h1',
              {'status': 'accepted', 'acceptedBy': 'vol1', 'acceptedAt': now}),
          denied);
      expect(
          await volunteer2.update('help_requests/h1',
              {'status': 'accepted', 'acceptedBy': 'vol2', 'acceptedAt': now}),
          allowed);
    });

    test('talebi yalnızca kabul eden gönüllü bırakır; ad ve süre silinmeli, '
        'reddedenler listesine kendini eklemeli', () async {
      await accepted();
      expect(
          await volunteer2.update(
              'help_requests/h1', {...released, 'declinedBy': ['vol2']},
              remove: progressFields),
          denied);
      expect(
          await student.update('help_requests/h1', released,
              remove: progressFields),
          denied);
      // Gönüllünün adı talepte kalamaz.
      expect(
          await volunteer.update('help_requests/h1', released,
              remove: ['acceptedAt', 'etaMinutes']),
          denied);
      // Kendini listeye eklemeden bırakamaz.
      expect(
          await volunteer.update(
              'help_requests/h1', {...released, 'declinedBy': <String>[]},
              remove: progressFields),
          denied);
      expect(
          await volunteer.update('help_requests/h1', released,
              remove: progressFields),
          allowed);
    });

    test('"yola çıktı" ve "yanına vardı" zamanını yalnızca kabul eden '
        'gönüllü, bir kez yazar', () async {
      await accepted();
      expect(await volunteer2.update('help_requests/h1', {'departedAt': now}),
          denied);
      expect(await student.update('help_requests/h1', {'arrivedAt': now}),
          denied);
      expect(await volunteer.update('help_requests/h1', {'departedAt': now}),
          allowed);
      expect(await volunteer.update('help_requests/h1', {'departedAt': now}),
          denied);
      expect(
          await volunteer.update(
              'help_requests/h1', {'arrivedAt': now, 'etaMinutes': 1}),
          denied);
      expect(await volunteer.update('help_requests/h1', {'arrivedAt': now}),
          allowed);
    });

    test('gönüllünün telefon numarası talebe yazılamaz', () async {
      await accepted();
      expect(
          await volunteer
              .update('help_requests/h1', {'volunteerPhone': '5551112233'}),
          denied);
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

  group('yönetici paneli', skip: skip, () {
    final staffNoRole = Client.as('staff2',
        anonymous: false, email: 'staff2@kastamonu.edu.tr', verified: true);
    final adminUnverified = Client.as('admin3',
        anonymous: false, email: 'admin3@kastamonu.edu.tr');
    final suspend = {
      'suspended': true,
      'suspendedBy': 'admin1',
      'suspendedAt': now,
    };

    setUp(() async {
      if (!running) return;
      await Client.owner.create('users/staff2', userDoc('user'));
      await Client.owner.create('users/admin3', userDoc('admin'));
      await Client.owner.create('users/stu1', userDoc('user'));
    });

    test('kullanıcı mailini ve doğrulama durumunu yalnızca token\'daki '
        'değerle yazar; pasiflik alanını yazamaz', () async {
      expect(
          await volunteer.update('users/vol1', {
            'email': 'vol1@ogr.kastamonu.edu.tr',
            'emailVerified': true,
          }),
          allowed);
      expect(
          await volunteer.update(
              'users/vol1', {'email': 'baskasi@ogr.kastamonu.edu.tr'}),
          denied);
      expect(await student.update('users/stu1', {'emailVerified': true}),
          denied);
      expect(
          await volunteer.update('users/vol1',
              {'suspended': false, 'suspendedBy': 'vol1', 'suspendedAt': now}),
          denied);
    });

    test('yönetici gönüllüleri listeler; gönüllü, öğrenci ve rolsüz '
        'personel listeleyemez', () async {
      expect(await admin.queryEquals('users', 'role', 'volunteer'), allowed);
      expect(
          await volunteer.queryEquals('users', 'role', 'volunteer'), denied);
      expect(await student.queryEquals('users', 'role', 'volunteer'), denied);
      expect(
          await staffNoRole.queryEquals('users', 'role', 'volunteer'), denied);
      expect(await adminUnverified.queryEquals('users', 'role', 'volunteer'),
          denied);
    });

    test('yetkisiz kullanıcı gönüllüyü pasife alamaz; yönetici alır ve '
        'kimin aldığı kaydedilir', () async {
      for (final (who, by) in [
        (volunteer2, 'vol2'),
        (student, 'stu1'),
        (staffNoRole, 'staff2'),
        (adminUnverified, 'admin3'),
        (anon, 'anon1'),
      ]) {
        expect(
            await who.update('users/vol1', {...suspend, 'suspendedBy': by}),
            denied,
            reason: by);
      }
      // Başkası adına kaydedemez.
      expect(
          await admin.update('users/vol1', {...suspend, 'suspendedBy': 'x'}),
          denied);
      // Rol değiştiremez, gönüllü olmayanı pasife alamaz.
      expect(await admin.update('users/vol1', {...suspend, 'role': 'user'}),
          denied);
      expect(await admin.update('users/stu1', suspend), denied);
      expect(
          await admin.update('users/vol1', {...suspend, 'isAvailable': false}),
          allowed);
    });

    test('pasif gönüllü müsait olamaz, talep göremez ve kabul edemez; '
        'kendini yeniden etkinleştiremez', () async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      await volunteer.create('volunteer_presence/vol1',
          {'available': true, 'updatedAt': now});
      expect(await admin.update('users/vol1', suspend), allowed);
      // Yönetici müsait sayaçtan düşürür.
      expect(
          await admin.update('volunteer_presence/vol1',
              {'available': true, 'updatedAt': now}),
          denied);
      expect(
          await admin.update('volunteer_presence/vol1',
              {'available': false, 'updatedAt': now}),
          allowed);
      expect(
          await volunteer.update('volunteer_presence/vol1',
              {'available': true, 'updatedAt': now}),
          denied);
      expect(await volunteer.get('help_requests/h1'), denied);
      expect(
          await volunteer.update('help_requests/h1',
              {'status': 'accepted', 'acceptedBy': 'vol1', 'acceptedAt': now}),
          denied);
      expect(
          await volunteer.update('users/vol1', {
            'suspended': false,
            'suspendedBy': 'vol1',
            'suspendedAt': now,
          }),
          denied);
      // Yönetici yeniden etkinleştirir.
      expect(
          await admin.update('users/vol1', {...suspend, 'suspended': false}),
          allowed);
      expect(
          await volunteer.update('help_requests/h1',
              {'status': 'accepted', 'acceptedBy': 'vol1', 'acceptedAt': now}),
          allowed);
    });

    test('yönetici tüm talepleri okur; gönüllü ve öğrenci tarih '
        'sorgusuyla tüm talepleri okuyamaz', () async {
      await student.create('help_requests/h1', helpDoc('stu1'));
      final since = [('createdAt', 'GREATER_THAN_OR_EQUAL', DateTime(2020))];
      expect(await admin.query('help_requests', since), allowed);
      expect(await volunteer.query('help_requests', since), denied);
      expect(await student.query('help_requests', since), denied);
      expect(await staffNoRole.query('help_requests', since), denied);
    });

    test('"İlgileniyorum": yönetici birime düşen talebi üstlenir ve kendisi '
        'kabul eden olarak kaydedilir', () async {
      await student.create(
          'help_requests/h1', {...helpDoc('stu1'), 'stage': 'staff'});
      final claim = {
        'status': 'accepted',
        'acceptedBy': 'admin1',
        'acceptedAt': now,
        'volunteerName': 'Engelli Öğrenci Birimi',
        'claimedByStaff': true,
      };
      // Gönüllü "birim" gibi üstlenemez.
      expect(
          await volunteer.update('help_requests/h1',
              {...claim, 'acceptedBy': 'vol1'}),
          denied);
      // Başkası adına üstlenilemez.
      expect(
          await admin.update(
              'help_requests/h1', {...claim, 'acceptedBy': 'vol1'}),
          denied);
      expect(await admin.update('help_requests/h1', claim), allowed);
      // Artık başka biri kabul edemez.
      expect(
          await volunteer.update('help_requests/h1',
              {'status': 'accepted', 'acceptedBy': 'vol1', 'acceptedAt': now}),
          denied);
      // Personel konumu paylaşılırsa okur, yardımı tamamlar.
      await student.create('help_locations/h1', locationDoc('stu1', 'admin1'));
      expect(await admin.get('help_locations/h1'), allowed);
      expect(
          await admin.update(
              'help_requests/h1', {'status': 'completed', 'closedAt': now}),
          allowed);
    });

    test('birime düşmemiş talep "birim" olarak üstlenilemez', () async {
      await student.create(
          'help_requests/h1', {...helpDoc('stu1'), 'stage': 'all'});
      expect(
          await admin.update('help_requests/h1', {
            'status': 'accepted',
            'acceptedBy': 'admin1',
            'acceptedAt': now,
            'claimedByStaff': true,
          }),
          denied);
    });

    test('engel kararı: kim karar verdi ve açıklama kaydedilir; yetkisiz '
        'kullanıcı karar veremez', () async {
      await anon.create('reports/r1', reportDoc('anon1'));
      final decision = {
        'status': 'rejected',
        'reviewedBy': 'admin1',
        'reviewedAt': now,
        'reviewerName': 'Birim Personeli',
        'reviewNote': 'Yerinde kontrol edildi, engel yok.',
      };
      for (final (who, by) in [
        (volunteer, 'vol1'),
        (student, 'stu1'),
        (staffNoRole, 'staff2'),
        (adminUnverified, 'admin3'),
      ]) {
        expect(
            await who.update('reports/r1', {...decision, 'reviewedBy': by}),
            denied,
            reason: by);
      }
      expect(
          await admin.update(
              'reports/r1', {...decision, 'reviewNote': 'x' * 301}),
          denied);
      expect(
          await admin.update('reports/r1', {...decision, 'reviewedBy': 'x'}),
          denied);
      expect(await admin.update('reports/r1', decision), allowed);
      // Karar bir kez verilir.
      expect(
          await admin.update('reports/r1', {...decision, 'status': 'approved'}),
          denied);
    });

    test('onayda bitiş tarihi zorunlu', () async {
      await anon.create('reports/r1', reportDoc('anon1'));
      final approve = {
        'status': 'approved',
        'reviewedBy': 'admin1',
        'reviewedAt': now,
        'closesEdge': false,
      };
      expect(await admin.update('reports/r1', approve), denied);
      expect(
          await admin.update('reports/r1', {
            ...approve,
            'expiresAt': now.add(const Duration(days: 3)),
            'reviewNote': 'Kazı üç gün sürecek.',
          }),
          allowed);
    });
  });
}
