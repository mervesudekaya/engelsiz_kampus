import '../models/campus_edge.dart';
import '../models/campus_graph.dart';

/// Bir kenarın maliyeti. null dönerse kenar aramada hiç kullanılmaz
/// (ör. "merdivenden kesinlikle kaçın" seçiliyken merdivenli kenar).
typedef EdgeCostFunction = double? Function(CampusEdge edge);

enum RouteFailureReason { startNotFound, targetNotFound, noPath }

/// Rota aramasının sonucu. Rota bulunamazsa null yerine bu nesne,
/// [failureReason] ve kullanıcıya okunabilecek [failureMessage] ile döner.
class RouteResult {
  final String startId;
  final String targetId;

  /// Baştan sona ziyaret edilen düğümler (başlangıç ve hedef dahil).
  final List<String> nodeIds;

  /// Sırasıyla yürünecek kenarlar; nodeIds.length - 1 adet.
  final List<CampusEdge> edges;

  /// Kullanılan maliyet fonksiyonuna göre toplam maliyet
  /// (metre değil; erişilebilir rotada cezalar da dahildir).
  final double totalCost;

  final RouteFailureReason? failureReason;
  final String? failureMessage;

  const RouteResult._({
    required this.startId,
    required this.targetId,
    this.nodeIds = const [],
    this.edges = const [],
    this.totalCost = 0,
    this.failureReason,
    this.failureMessage,
  });

  bool get found => failureReason == null;

  double get lengthMeters =>
      edges.fold(0.0, (sum, edge) => sum + edge.lengthMeters);
}

/// [startId]'den [targetId]'ye en düşük maliyetli rotayı Dijkstra
/// algoritmasıyla bulur. Kapalı kenarlar ([CampusEdge.isClosed]) her zaman
/// atlanır; [edgeCost] null döndüğü kenarlar da atlanır.
RouteResult findRoute(
  CampusGraph graph,
  String startId,
  String targetId,
  EdgeCostFunction edgeCost,
) {
  if (!graph.nodes.containsKey(startId)) {
    return RouteResult._(
      startId: startId,
      targetId: targetId,
      failureReason: RouteFailureReason.startNotFound,
      failureMessage: 'Başlangıç noktası bulunamadı: $startId',
    );
  }
  if (!graph.nodes.containsKey(targetId)) {
    return RouteResult._(
      startId: startId,
      targetId: targetId,
      failureReason: RouteFailureReason.targetNotFound,
      failureMessage: 'Hedef noktası bulunamadı: $targetId',
    );
  }

  final bestCost = <String, double>{startId: 0};
  // Rotayı geri kurmak için: düğüm -> oraya hangi kenarla gelindi.
  final cameFromEdge = <String, CampusEdge>{};
  final cameFromNode = <String, String>{};
  final finished = <String>{};
  // Mesaj için: aramada karşılaşılıp kullanılmayan kenarlar.
  final skippedClosed = <String>{};
  final skippedBySettings = <String>{};

  final queue = _MinHeap()..push(startId, 0);

  while (queue.isNotEmpty) {
    final (current, cost) = queue.pop();
    // Aynı düğüm kuyruğa birden çok kez girebilir; eski kayıtları atla.
    if (!finished.add(current)) continue;
    if (current == targetId) break;

    for (final edge in graph.outgoingEdges(current)) {
      if (edge.isClosed) {
        skippedClosed.add(edge.id);
        continue;
      }
      final edgeCostValue = edgeCost(edge);
      if (edgeCostValue == null) {
        skippedBySettings.add(edge.id);
        continue;
      }
      if (edgeCostValue < 0) {
        throw ArgumentError('Kenar maliyeti negatif olamaz: ${edge.id}');
      }

      final next = edge.fromNodeId == current ? edge.toNodeId : edge.fromNodeId;
      if (finished.contains(next)) continue;

      final newCost = cost + edgeCostValue;
      if (newCost < (bestCost[next] ?? double.infinity)) {
        bestCost[next] = newCost;
        cameFromEdge[next] = edge;
        cameFromNode[next] = current;
        queue.push(next, newCost);
      }
    }
  }

  if (!finished.contains(targetId)) {
    final details = <String>[
      if (skippedClosed.isNotEmpty)
        '${skippedClosed.length} kapalı yol kullanılmadı',
      if (skippedBySettings.isNotEmpty)
        '${skippedBySettings.length} yol ayarlar nedeniyle '
            '(ör. merdiven yasağı) aramadan çıkarıldı',
    ];
    final startName = graph.nodes[startId]!.name;
    final targetName = graph.nodes[targetId]!.name;
    return RouteResult._(
      startId: startId,
      targetId: targetId,
      failureReason: RouteFailureReason.noPath,
      failureMessage:
          '$startName noktasından $targetName noktasına '
          'kullanılabilir bir yol yok.'
          '${details.isEmpty ? '' : ' (${details.join('; ')})'}',
    );
  }

  // Hedeften geriye doğru yürüyerek rotayı kur.
  final nodeIds = <String>[targetId];
  final edges = <CampusEdge>[];
  var node = targetId;
  while (node != startId) {
    edges.add(cameFromEdge[node]!);
    node = cameFromNode[node]!;
    nodeIds.add(node);
  }

  return RouteResult._(
    startId: startId,
    targetId: targetId,
    nodeIds: nodeIds.reversed.toList(),
    edges: edges.reversed.toList(),
    totalCost: bestCost[targetId]!,
  );
}

/// En küçük maliyetli düğümü hızlıca veren basit ikili yığın (binary heap).
/// Dart'ın çekirdek kütüphanesinde öncelik kuyruğu olmadığı ve ek paket
/// eklemek istemediğimiz için burada yazıldı.
class _MinHeap {
  final List<(String, double)> _items = [];

  bool get isNotEmpty => _items.isNotEmpty;

  void push(String nodeId, double cost) {
    _items.add((nodeId, cost));
    // Yeni elemanı ebeveyninden küçük olduğu sürece yukarı taşı.
    var i = _items.length - 1;
    while (i > 0) {
      final parent = (i - 1) ~/ 2;
      if (_items[parent].$2 <= _items[i].$2) break;
      _swap(i, parent);
      i = parent;
    }
  }

  (String, double) pop() {
    final top = _items.first;
    final last = _items.removeLast();
    if (_items.isNotEmpty) {
      _items[0] = last;
      // Kökteki elemanı küçük çocuğundan büyük olduğu sürece aşağı taşı.
      var i = 0;
      while (true) {
        final left = 2 * i + 1;
        final right = left + 1;
        var smallest = i;
        if (left < _items.length && _items[left].$2 < _items[smallest].$2) {
          smallest = left;
        }
        if (right < _items.length && _items[right].$2 < _items[smallest].$2) {
          smallest = right;
        }
        if (smallest == i) break;
        _swap(i, smallest);
        i = smallest;
      }
    }
    return top;
  }

  void _swap(int a, int b) {
    final tmp = _items[a];
    _items[a] = _items[b];
    _items[b] = tmp;
  }
}
