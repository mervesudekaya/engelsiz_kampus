import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ekran okuyucunun (TalkBack / VoiceOver) sağa kaydırarak okuyacağı
/// öğeler, sırasıyla. Etiketi olmayan kapsayıcılar atlanır.
List<String> readingOrder(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    if (_text(node).isNotEmpty) _text(node),
];

String _text(SemanticsNode node) {
  final data = node.getSemanticsData();
  return [
    data.label,
    data.value,
  ].where((s) => s.trim().isNotEmpty).join(' ').trim();
}

bool _interactive(SemanticsNode node) {
  final data = node.getSemanticsData();
  return data.hasAction(SemanticsAction.tap) ||
      data.flagsCollection.isTextField;
}

/// Ekrandaki etkileşimli öğeler (dokunulabilir ya da metin kutusu).
List<SemanticsNode> interactiveNodes(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    if (_interactive(node)) node,
];

/// Etkileşimli öğelerin etiketleri, okunma sırasıyla.
List<String> interactiveLabels(WidgetTester tester) => [
  for (final node in interactiveNodes(tester)) _text(node),
];

/// Tüm etkileşimli öğeler en az [min] x [min] dp mi? Uymayanların
/// etiketleri ve boyutları döner.
List<String> smallTargets(WidgetTester tester, {double min = 64}) => [
  for (final node in interactiveNodes(tester))
    if (node.rect.width < min - 0.5 || node.rect.height < min - 0.5)
      '${_text(node)}: ${node.rect.size}',
];
