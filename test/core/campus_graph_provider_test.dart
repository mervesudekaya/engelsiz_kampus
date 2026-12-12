import 'dart:convert';
import 'dart:io';

import 'package:engelsiz_kampus/core/data/campus_graph_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final demo = File('assets/data/campus_graph_demo.json').readAsStringSync();

  test('demo verisi doğrulanıp yüklenir', () {
    expect(parseCampusGraph(demo).nodes, hasLength(13));
  });

  test('geçersiz JSON anlaşılır hata verir', () {
    expect(
      () => parseCampusGraph('{ bozuk'),
      throwsA(
        isA<GraphLoadException>().having(
          (e) => e.message,
          'message',
          contains('geçerli bir JSON'),
        ),
      ),
    );
  });

  test('doğrulama hataları ayrıntılarıyla raporlanır', () {
    final json = jsonDecode(demo) as Map<String, dynamic>;
    (json['edges'] as List).first['stairsCount'] = -3;
    expect(
      () => parseCampusGraph(jsonEncode(json)),
      throwsA(
        isA<GraphLoadException>()
            .having((e) => e.message, 'message', contains('1 hata bulundu'))
            .having((e) => e.details.single, 'details', contains('negatif')),
      ),
    );
  });

  test('en dışta nesne olmayan veri reddedilir', () {
    expect(() => parseCampusGraph('[]'), throwsA(isA<GraphLoadException>()));
  });
}
