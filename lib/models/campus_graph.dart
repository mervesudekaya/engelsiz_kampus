import 'campus_edge.dart';
import 'campus_node.dart';

/// Düğümleri ve kenarları bir arada tutar; her düğümden çıkan kenarları
/// hızlı bulmak için bir komşuluk listesi kurar.
class CampusGraph {
  final Map<String, CampusNode> nodes;
  final List<CampusEdge> edges;

  /// düğüm id -> o düğümden yürünebilecek kenarlar.
  /// Çift yönlü kenar iki ucun listesine de eklenir, tek yönlü kenar
  /// yalnızca fromNodeId'nin listesine. Kapalı kenarlar da buradadır;
  /// onları elemek rota aramasının işidir.
  final Map<String, List<CampusEdge>> _outgoing = {};

  CampusGraph({required List<CampusNode> nodes, required this.edges})
    : nodes = {for (final node in nodes) node.id: node} {
    for (final edge in edges) {
      _outgoing.putIfAbsent(edge.fromNodeId, () => []).add(edge);
      if (edge.isBidirectional) {
        _outgoing.putIfAbsent(edge.toNodeId, () => []).add(edge);
      }
    }
  }

  /// {"nodes": [...], "edges": [...]} biçimindeki JSON'u okur.
  /// Veri hatalarını görmek için önce GraphValidator.validate çağrılmalı.
  factory CampusGraph.fromJson(Map<String, dynamic> json) {
    return CampusGraph(
      nodes: (json['nodes'] as List)
          .map((n) => CampusNode.fromJson(n as Map<String, dynamic>))
          .toList(),
      edges: (json['edges'] as List)
          .map((e) => CampusEdge.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  /// [edgeId] kenarı kapatılmış yeni bir graf (bu graf değişmez).
  CampusGraph withEdgeClosed(String edgeId) => withEdgesClosed({edgeId});

  /// [edgeIds] kenarları kapatılmış yeni bir graf (bu graf değişmez).
  CampusGraph withEdgesClosed(Set<String> edgeIds) => CampusGraph(
    nodes: nodes.values.toList(),
    edges: [
      for (final e in edges)
        edgeIds.contains(e.id) ? e.copyWith(isClosed: true) : e,
    ],
  );

  List<CampusEdge> outgoingEdges(String nodeId) =>
      _outgoing[nodeId] ?? const [];
}
