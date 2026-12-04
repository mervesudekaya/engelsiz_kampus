import 'package:engelsiz_kampus/routing/graph_validator.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> rawNode(String id, {String type = 'junction'}) => {
      'id': id,
      'name': id,
      'type': type,
      'latitude': 0,
      'longitude': 0,
    };

Map<String, dynamic> rawEdge(String id, String from, String to,
        {num length = 10, String tactile = 'full', String slope = 'flat'}) =>
    {
      'id': id,
      'fromNodeId': from,
      'toNodeId': to,
      'lengthMeters': length,
      'stairsCount': 0,
      'curbCount': 0,
      'hasRamp': false,
      'tactileSurface': tactile,
      'slope': slope,
      'hasVehicleCrossing': false,
      'isClosed': false,
      'isBidirectional': true,
    };

List<IssueType> typesOf(Map<String, dynamic> json) =>
    GraphValidator.validate(json).map((i) => i.type).toList();

void main() {
  group('GraphValidator', () {
    test('temiz graf için sorun yok', () {
      expect(
          GraphValidator.validate({
            'nodes': [rawNode('A'), rawNode('B')],
            'edges': [rawEdge('ab', 'A', 'B')],
          }),
          isEmpty);
    });

    test('tekrarlanan düğüm ve kenar id', () {
      expect(
          typesOf({
            'nodes': [rawNode('A'), rawNode('A'), rawNode('B')],
            'edges': [rawEdge('e', 'A', 'B'), rawEdge('e', 'B', 'A')],
          }),
          [IssueType.duplicateId, IssueType.duplicateId]);
    });

    test('olmayan düğüme giden kenar', () {
      final issues = GraphValidator.validate({
        'nodes': [rawNode('A')],
        'edges': [rawEdge('ax', 'A', 'X')],
      });
      expect(issues.single.type, IssueType.unknownNode);
      expect(issues.single.message, contains('X'));
    });

    test('negatif uzunluk', () {
      expect(
          typesOf({
            'nodes': [rawNode('A'), rawNode('B')],
            'edges': [rawEdge('ab', 'A', 'B', length: -5)],
          }),
          [IssueType.negativeValue]);
    });

    test('geçersiz enum değerleri', () {
      expect(
          typesOf({
            'nodes': [rawNode('A', type: 'kapi'), rawNode('B')],
            'edges': [rawEdge('ab', 'A', 'B', tactile: 'yarim', slope: 'dik')],
          }),
          [IssueType.invalidEnum, IssueType.invalidEnum, IssueType.invalidEnum]);
    });

    test('bağlantısız bileşenler', () {
      final issues = GraphValidator.validate({
        'nodes': [rawNode('A'), rawNode('B'), rawNode('C'), rawNode('D')],
        'edges': [rawEdge('ab', 'A', 'B'), rawEdge('bc', 'B', 'C')],
      });
      expect(issues.single.type, IssueType.disconnected);
      expect(issues.single.message, contains('D'));
    });
  });
}
