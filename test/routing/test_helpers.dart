import 'dart:convert';
import 'dart:io';

import 'package:engelsiz_kampus/models/campus_edge.dart';
import 'package:engelsiz_kampus/models/campus_graph.dart';
import 'package:engelsiz_kampus/models/campus_node.dart';

/// Testlerde kısa yazmak için: yalnızca id'si verilen bir kavşak düğümü.
CampusNode node(String id) => CampusNode(
      id: id,
      name: id,
      type: NodeType.junction,
      latitude: 0,
      longitude: 0,
    );

/// Varsayılan olarak engelsiz, açık, çift yönlü bir kenar.
CampusEdge edge(
  String id,
  String from,
  String to,
  double length, {
  int stairs = 0,
  int curbs = 0,
  TactileSurface tactile = TactileSurface.full,
  bool vehicleCrossing = false,
  bool closed = false,
  bool bidirectional = true,
}) =>
    CampusEdge(
      id: id,
      fromNodeId: from,
      toNodeId: to,
      lengthMeters: length,
      stairsCount: stairs,
      curbCount: curbs,
      hasRamp: false,
      tactileSurface: tactile,
      slope: Slope.flat,
      hasVehicleCrossing: vehicleCrossing,
      isClosed: closed,
      isBidirectional: bidirectional,
    );

CampusGraph graph(List<String> nodeIds, List<CampusEdge> edges) =>
    CampusGraph(nodes: nodeIds.map(node).toList(), edges: edges);

/// `flutter test` proje kökünden çalıştığı için göreli yol yeterli.
Map<String, dynamic> loadDemoJson() =>
    jsonDecode(File('assets/data/campus_graph_demo.json').readAsStringSync())
        as Map<String, dynamic>;
