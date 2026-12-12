import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/campus_graph.dart';
import '../../routing/graph_validator.dart';

const demoGraphAssetPath = 'assets/data/campus_graph_demo.json';

/// Kampüs verisi yüklenemediğinde kullanıcıya gösterilecek hata.
class GraphLoadException implements Exception {
  /// Kullanıcıya gösterilecek ana açıklama.
  final String message;

  /// Ayrıntılar (ör. doğrulayıcının bulduğu her hata bir satır).
  final List<String> details;

  const GraphLoadException(this.message, [this.details = const []]);

  @override
  String toString() => 'GraphLoadException: $message ${details.join(' | ')}';
}

/// Ham JSON metnini okur, [GraphValidator] ile doğrular ve grafı kurar.
/// Herhangi bir sorunda [GraphLoadException] fırlatır.
CampusGraph parseCampusGraph(String raw) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException catch (e) {
    throw GraphLoadException(
      'Kampüs verisi okunamadı: dosya geçerli bir JSON değil.',
      [e.message],
    );
  }
  if (decoded is! Map<String, dynamic>) {
    throw const GraphLoadException(
      'Kampüs verisi beklenen biçimde değil: en dışta bir nesne olmalı.',
    );
  }

  final List<ValidationIssue> issues;
  try {
    issues = GraphValidator.validate(decoded);
  } catch (e) {
    throw GraphLoadException(
      'Kampüs verisi beklenen biçimde değil, doğrulanamadı.',
      [e.toString()],
    );
  }
  if (issues.isNotEmpty) {
    throw GraphLoadException(
      'Kampüs verisinde ${issues.length} hata bulundu. Güvenli bir rota '
      'verilemeyeceği için harita kullanılmıyor.',
      issues.map((i) => i.message).toList(),
    );
  }

  try {
    return CampusGraph.fromJson(decoded);
  } catch (e) {
    throw GraphLoadException(
      'Kampüs verisi okunurken beklenmeyen bir hata oluştu.',
      [e.toString()],
    );
  }
}

/// Demo graf dosyasının ham metni. Testlerde başka bir metinle
/// değiştirilebilir (override).
final campusGraphJsonProvider = FutureProvider<String>(
  (ref) => rootBundle.loadString(demoGraphAssetPath),
  // Veri hatası tekrar denemekle düzelmez; otomatik yeniden deneme kapalı.
  retry: (_, _) => null,
);

/// Graf dosyası uydurma demo verisi mi? Dosyanın en dış nesnesinde
/// "_demo_notu" alanı ya da `"isDemo": true` varsa demo sayılır. Gerçek
/// kampüs verisinde ikisi de olmamalıdır.
bool isDemoGraphJson(String raw) {
  try {
    final decoded = jsonDecode(raw);
    return decoded is Map &&
        (decoded.containsKey('_demo_notu') || decoded['isDemo'] == true);
  } on FormatException {
    return true;
  }
}

/// Yüklü graf demo verisi mi? (Analiz sonuçlarındaki "Demo veri" etiketi.)
/// Graf henüz yüklenmediyse güvenli taraf: demo.
final campusGraphIsDemoProvider = Provider<bool>((ref) {
  final raw = ref.watch(campusGraphJsonProvider).value;
  return raw == null || isDemoGraphJson(raw);
});

/// Doğrulanmış kampüs grafı. Uygulama kabuğu bu veri hazır olmadan
/// ekranları göstermez; bu yüzden ekranlar `requireValue` kullanabilir.
final campusGraphProvider = FutureProvider<CampusGraph>(
  (ref) async =>
      parseCampusGraph(await ref.watch(campusGraphJsonProvider.future)),
  retry: (_, _) => null,
);
