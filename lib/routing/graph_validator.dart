import '../models/campus_edge.dart';
import '../models/campus_node.dart';

enum IssueType {
  missingField,
  duplicateId,
  unknownNode,
  negativeValue,
  invalidEnum,
  disconnected,
}

class ValidationIssue {
  final IssueType type;
  final String message;

  const ValidationIssue(this.type, this.message);

  @override
  String toString() => '[${type.name}] $message';
}

/// Graf verisini, model nesnelerine dönüştürülmeden ÖNCE ham JSON üzerinde
/// kontrol eder. Böylece fromJson'un çökeceği hatalar (ör. geçersiz enum)
/// de okunur bir mesajla raporlanır. Boş liste = sorun yok.
class GraphValidator {
  static List<ValidationIssue> validate(Map<String, dynamic> json) {
    final issues = <ValidationIssue>[];
    final rawNodes = json['nodes'];
    final rawEdges = json['edges'];
    if (rawNodes is! List || rawEdges is! List) {
      return [
        const ValidationIssue(
          IssueType.missingField,
          '"nodes" ve "edges" liste olmalı.',
        ),
      ];
    }

    // --- Düğümler ---
    final nodeIds = <String>{};
    for (final raw in rawNodes) {
      final node = raw as Map<String, dynamic>;
      final id = node['id'];
      if (id is! String || id.isEmpty) {
        issues.add(
          ValidationIssue(
            IssueType.missingField,
            'id alanı olmayan düğüm: $node',
          ),
        );
        continue;
      }
      if (!nodeIds.add(id)) {
        issues.add(
          ValidationIssue(IssueType.duplicateId, 'Tekrarlanan düğüm id: $id'),
        );
      }
      for (final field in ['name', 'latitude', 'longitude']) {
        if (node[field] == null) {
          issues.add(
            ValidationIssue(
              IssueType.missingField,
              'Düğüm $id: "$field" alanı eksik.',
            ),
          );
        }
      }
      _checkEnum(issues, 'Düğüm $id', 'type', node['type'], NodeType.values);
    }

    // --- Kenarlar ---
    final edgeIds = <String>{};
    // Bağlantı kontrolü için yönsüz komşuluk (kapalı kenarlar dahil:
    // burada verinin yapısını kontrol ediyoruz, o günkü kullanılabilirliği değil).
    final neighbours = {for (final id in nodeIds) id: <String>{}};
    for (final raw in rawEdges) {
      final edge = raw as Map<String, dynamic>;
      final id = edge['id'];
      if (id is! String || id.isEmpty) {
        issues.add(
          ValidationIssue(
            IssueType.missingField,
            'id alanı olmayan kenar: $edge',
          ),
        );
        continue;
      }
      if (!edgeIds.add(id)) {
        issues.add(
          ValidationIssue(IssueType.duplicateId, 'Tekrarlanan kenar id: $id'),
        );
      }

      final from = edge['fromNodeId'];
      final to = edge['toNodeId'];
      for (final (field, value) in [('fromNodeId', from), ('toNodeId', to)]) {
        if (value is! String) {
          issues.add(
            ValidationIssue(
              IssueType.missingField,
              'Kenar $id: "$field" alanı eksik.',
            ),
          );
        } else if (!nodeIds.contains(value)) {
          issues.add(
            ValidationIssue(
              IssueType.unknownNode,
              'Kenar $id olmayan bir düğüme bağlanıyor: $value',
            ),
          );
        }
      }
      if (nodeIds.contains(from) && nodeIds.contains(to)) {
        neighbours[from]!.add(to as String);
        neighbours[to]!.add(from as String);
      }

      for (final field in ['lengthMeters', 'stairsCount', 'curbCount']) {
        final value = edge[field];
        if (value is! num) {
          issues.add(
            ValidationIssue(
              IssueType.missingField,
              'Kenar $id: "$field" sayı olmalı.',
            ),
          );
        } else if (value < 0) {
          issues.add(
            ValidationIssue(
              IssueType.negativeValue,
              'Kenar $id: "$field" negatif olamaz ($value).',
            ),
          );
        }
      }
      for (final field in [
        'hasRamp',
        'hasVehicleCrossing',
        'isClosed',
        'isBidirectional',
      ]) {
        if (edge[field] is! bool) {
          issues.add(
            ValidationIssue(
              IssueType.missingField,
              'Kenar $id: "$field" true/false olmalı.',
            ),
          );
        }
      }
      _checkEnum(
        issues,
        'Kenar $id',
        'tactileSurface',
        edge['tactileSurface'],
        TactileSurface.values,
      );
      _checkEnum(issues, 'Kenar $id', 'slope', edge['slope'], Slope.values);
    }

    // --- Bağlantısız bileşenler ---
    final components = _components(neighbours);
    if (components.length > 1) {
      // En büyük bileşen "ana kampüs" sayılır, diğerleri kopuk raporlanır.
      components.sort((a, b) => b.length.compareTo(a.length));
      for (final component in components.skip(1)) {
        issues.add(
          ValidationIssue(
            IssueType.disconnected,
            'Ana graftan kopuk düğümler: ${component.join(', ')}',
          ),
        );
      }
    }

    return issues;
  }

  static void _checkEnum(
    List<ValidationIssue> issues,
    String owner,
    String field,
    Object? value,
    List<Enum> allowed,
  ) {
    final names = allowed.map((e) => e.name).toList();
    if (!names.contains(value)) {
      issues.add(
        ValidationIssue(
          IssueType.invalidEnum,
          '$owner: "$field" geçersiz ($value). İzin verilenler: ${names.join('/')}',
        ),
      );
    }
  }

  /// Yönsüz grafın bağlı bileşenlerini basit bir genişlik öncelikli arama
  /// ile bulur.
  static List<List<String>> _components(Map<String, Set<String>> neighbours) {
    final visited = <String>{};
    final result = <List<String>>[];
    for (final start in neighbours.keys) {
      if (visited.contains(start)) continue;
      final component = <String>[];
      final queue = [start];
      visited.add(start);
      while (queue.isNotEmpty) {
        final current = queue.removeLast();
        component.add(current);
        for (final next in neighbours[current]!) {
          if (visited.add(next)) queue.add(next);
        }
      }
      result.add(component);
    }
    return result;
  }
}
