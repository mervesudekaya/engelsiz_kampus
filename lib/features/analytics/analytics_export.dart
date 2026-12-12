import 'dart:convert';

import '../../routing/cost_profiles.dart';
import 'route_analysis.dart';

/// Demo grafla üretilen sonuçlara eklenen etiket.
const demoDataLabel = 'Demo veri';
const demoDataWarning =
    'Bu sonuçlar uydurma demo kampüs verisiyle üretilmiştir; gerçek bir '
    'kampüsü temsil etmez.';

String _number(double? v) => v == null ? '' : v.toStringAsFixed(1);

String _csvField(Object? value) {
  final s = value?.toString() ?? '';
  return s.contains(RegExp(r'[",\n\r]')) ? '"${s.replaceAll('"', '""')}"' : s;
}

/// Sonuç tablosunu CSV olarak verir: virgülle ayrılmış, ondalık ayırıcı
/// nokta, UTF-8 (Excel Türkçe karakterleri doğru göstersin diye BOM ile).
/// Bulunamayan rotalarda sayı hücreleri boştur.
String analysisToCsv(
  RouteAnalysis analysis, {
  required CostProfile profile,
  required bool isDemoData,
}) {
  final rows = <List<Object?>>[
    [
      'baslangic_id',
      'baslangic',
      'hedef_id',
      'hedef',
      'en_kisa_mesafe_m',
      'en_kisa_engel_sayisi',
      'erisilebilir_mesafe_m',
      'erisilebilir_engel_sayisi',
      'mesafe_farki_m',
      'engel_farki',
      'rota_bulundu',
      'ayni_rota',
      'profil',
      'veri',
    ],
    for (final r in analysis.results)
      [
        r.startId,
        r.startName,
        r.targetId,
        r.targetName,
        _number(r.shortestDistance),
        r.shortestObstacles,
        _number(r.accessibleDistance),
        r.accessibleObstacles,
        _number(r.distanceDifference),
        r.obstacleDifference,
        r.found ? 'evet' : 'hayir',
        r.found ? (r.sameRoute ? 'evet' : 'hayir') : '',
        profile.label,
        isDemoData ? demoDataLabel : 'Gerçek veri',
      ],
  ];
  return '﻿${rows.map((r) => r.map(_csvField).join(',')).join('\r\n')}\r\n';
}

/// Analizin tamamı (katsayılar, özet, çiftler) JSON olarak.
String analysisToJson(
  RouteAnalysis analysis, {
  required CostProfile profile,
  required bool isDemoData,
  DateTime? createdAt,
}) {
  double? round1(double? v) =>
      v == null ? null : double.parse(v.toStringAsFixed(1));
  final data = {
    'veri': isDemoData ? demoDataLabel : 'Gerçek veri',
    if (isDemoData) 'uyari': demoDataWarning,
    'olusturulma': (createdAt ?? DateTime.now()).toIso8601String(),
    'profil': profile.label,
    'katsayilar': analysis.settings.toJson(),
    'engelSayisiTanimi':
        'merdivenli bölüm + bordür + kesintili kılavuz yüzey bölümü + '
        'araç geçişi + dik eğimli bölüm',
    'ozet': {
      ...analysis.summary.toJson(),
      'ortalamaMesafeFarkiMetre': round1(
        analysis.summary.averageDistanceDifference,
      ),
      'ortalamaEngelFarki': round1(analysis.summary.averageObstacleDifference),
    },
    'ciftler': [
      for (final r in analysis.results)
        {
          'baslangicId': r.startId,
          'baslangic': r.startName,
          'hedefId': r.targetId,
          'hedef': r.targetName,
          'rotaBulundu': r.found,
          if (!r.found) 'neden': r.failureMessage,
          'enKisa': r.shortest.found
              ? {
                  'mesafeMetre': round1(r.shortestDistance),
                  'engelSayisi': r.shortestObstacles,
                  'dugumler': r.shortest.nodeIds,
                }
              : null,
          'erisilebilir': r.accessible.found
              ? {
                  'mesafeMetre': round1(r.accessibleDistance),
                  'engelSayisi': r.accessibleObstacles,
                  'maliyet': round1(r.accessible.totalCost),
                  'dugumler': r.accessible.nodeIds,
                }
              : null,
          'mesafeFarkiMetre': round1(r.distanceDifference),
          'engelFarki': r.obstacleDifference,
          'ayniRota': r.found ? r.sameRoute : null,
        },
    ],
  };
  return const JsonEncoder.withIndent('  ').convert(data);
}
