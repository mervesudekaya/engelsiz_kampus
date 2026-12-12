import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_providers.dart';
import '../../core/data/campus_graph_provider.dart';
import '../../core/widgets/status_line.dart';
import '../../routing/cost_profiles.dart';
import '../../routing/route_cost.dart';
import '../route_comparison/route_plan.dart';
import 'analytics_controller.dart';
import 'analytics_export.dart';
import 'export_service.dart';
import 'route_analysis.dart';

String _m(double? v) => v == null ? '—' : '${v.round()}';
String _signed(num? v, {int digits = 0}) {
  if (v == null) return '—';
  // Türkçe ondalık ayırıcı: virgül.
  final s = v.toStringAsFixed(digits).replaceAll('.', ',');
  return v > 0 ? '+$s' : s;
}

/// Rota analizi: birden fazla çift için "en kısa" ve "erişilebilir"
/// algoritmaları toplu çalıştırır, katsayıların etkisini gösterir ve
/// sonuçları CSV/JSON olarak dışa aktarır.
class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDemo = ref.watch(campusGraphIsDemoProvider);
    final state = ref.watch(analyticsControllerProvider);
    final analysis = ref.watch(routeAnalysisProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Rota Analizi')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (isDemo) const _DemoDataLabel(),
            const StatusLine(
              kind: StatusKind.info,
              text:
                  'En kısa rota yalnızca uzunluğa bakar. Profil ve katsayılar '
                  'yalnızca erişilebilir rotayı etkiler. Onaylı engellerle '
                  'kapatılan yollar hesaba katılır.',
            ),
            const SectionHeader('Maliyet profili'),
            _ProfilePicker(selected: state.profile),
            const SectionHeader('Katsayılar'),
            _CoefficientEditor(settings: state.settings),
            const SectionHeader('Başlangıç-hedef çiftleri'),
            _PairEditor(pairs: state.pairs),
            const SectionHeader('Özet'),
            _SummaryCard(
              summary: analysis.summary,
              previous: state.previousSummary,
              isDemo: isDemo,
            ),
            const SectionHeader('Sonuç tablosu'),
            _ResultTable(analysis: analysis, isDemo: isDemo),
            const SectionHeader('Kenar bazlı maliyet dökümü'),
            _BreakdownSection(analysis: analysis, state: state),
            const SectionHeader('Dışa aktar'),
            _ExportButtons(analysis: analysis, profile: state.profile),
          ],
        ),
      ),
    );
  }
}

class _DemoDataLabel extends StatelessWidget {
  const _DemoDataLabel();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.science_outlined,
                color: scheme.onErrorContainer,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$demoDataLabel: $demoDataWarning',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: scheme.onErrorContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfilePicker extends ConsumerWidget {
  final CostProfile selected;

  const _ProfilePicker({required this.selected});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RadioGroup<CostProfile>(
          groupValue: selected,
          onChanged: (p) {
            if (p != null) {
              ref.read(analyticsControllerProvider.notifier).selectProfile(p);
            }
          },
          child: Column(
            children: [
              for (final p in CostProfile.values)
                RadioListTile<CostProfile>(
                  value: p,
                  title: Text(p.label),
                  subtitle: Text(p.description),
                  contentPadding: EdgeInsets.zero,
                ),
            ],
          ),
        ),
        if (selected == CostProfile.mobility)
          const StatusLine(kind: StatusKind.warning, text: wheelchairWarning),
      ],
    );
  }
}

class _CoefficientEditor extends ConsumerWidget {
  final RouteCostSettings settings;

  const _CoefficientEditor({required this.settings});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(analyticsControllerProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StatusLine(
          kind: StatusKind.info,
          text:
              'Her ceza, o engelden kaçınmak için kaç metre fazladan '
              'yürümeyi kabul ettiğinizi söyler. Elle değiştirince profil '
              '"Özel" olur.',
        ),
        for (final c in Coefficient.values)
          _CoefficientRow(
            coefficient: c,
            value: c.read(settings),
            onChanged: (v) => controller.setCoefficient(c, v),
          ),
        SwitchListTile(
          value: settings.avoidStairs,
          onChanged: controller.setAvoidStairs,
          title: const Text('Merdiven yasak'),
          subtitle: const Text(
            'Açıkken erişilebilir rota merdivenli yolları hiç kullanmaz.',
          ),
          contentPadding: EdgeInsets.zero,
        ),
      ],
    );
  }
}

class _CoefficientRow extends StatelessWidget {
  final Coefficient coefficient;
  final double value;
  final ValueChanged<double> onChanged;

  const _CoefficientRow({
    required this.coefficient,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = coefficient.label;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                '$label (${coefficient.unit}): ${value.round()}',
                style: theme.textTheme.bodyLarge,
              ),
            ),
          ),
          IconButton.outlined(
            onPressed: value <= 0
                ? null
                : () => onChanged(value - Coefficient.step),
            icon: const Icon(Icons.remove),
            tooltip: '$label azalt',
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            onPressed: value >= Coefficient.max
                ? null
                : () => onChanged(value + Coefficient.step),
            icon: const Icon(Icons.add),
            tooltip: '$label artır',
          ),
        ],
      ),
    );
  }
}

class _PairEditor extends ConsumerStatefulWidget {
  final List<(String, String)> pairs;

  const _PairEditor({required this.pairs});

  @override
  ConsumerState<_PairEditor> createState() => _PairEditorState();
}

class _PairEditorState extends ConsumerState<_PairEditor> {
  String? _start;
  String? _target;
  String? _message;
  bool _messageIsWarning = false;

  void _show(String text, {bool warning = false}) => setState(() {
    _message = text;
    _messageIsWarning = warning;
  });

  @override
  Widget build(BuildContext context) {
    final graph = ref.watch(routingGraphProvider);
    final controller = ref.read(analyticsControllerProvider.notifier);
    final nodes = graph.nodes.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    String name(String id) => graph.nodes[id]?.name ?? id;

    DropdownButtonFormField<String> picker(
      String label,
      String? value,
      ValueChanged<String?> onChanged,
    ) => DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final n in nodes)
          DropdownMenuItem(
            value: n.id,
            child: Text(n.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.pairs.length} çift seçili.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        for (final (i, (start, target)) in widget.pairs.indexed)
          Row(
            children: [
              Expanded(
                child: Text(
                  '${i + 1}. ${name(start)} → ${name(target)}',
                  semanticsLabel:
                      '${i + 1}. çift: ${name(start)} başlangıç, '
                      '${name(target)} hedef',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              IconButton(
                onPressed: () => controller.removePair(i),
                icon: const Icon(Icons.delete_outline),
                tooltip: '${i + 1}. çifti kaldır',
              ),
            ],
          ),
        const SizedBox(height: 8),
        picker('Başlangıç', _start, (v) => setState(() => _start = v)),
        const SizedBox(height: 8),
        picker('Hedef', _target, (v) => setState(() => _target = v)),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () {
            final start = _start, target = _target;
            if (start == null || target == null) {
              _show('Önce başlangıç ve hedef seçin.', warning: true);
              return;
            }
            final error = controller.addPair(start, target);
            error == null
                ? _show('Çift eklendi: ${name(start)} → ${name(target)}.')
                : _show(error, warning: true);
          },
          icon: const Icon(Icons.add),
          label: const Text('Çifti ekle'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () {
            final start = _start;
            if (start == null) {
              _show('Önce bir başlangıç seçin.', warning: true);
              return;
            }
            final added = controller.addAllFrom(start);
            _show('${name(start)} noktasından $added çift eklendi.');
          },
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
          child: const Text('Başlangıçtan tüm noktalara çift ekle'),
        ),
        if (_message != null)
          Semantics(
            liveRegion: true,
            child: StatusLine(
              kind: _messageIsWarning ? StatusKind.warning : StatusKind.good,
              text: _message!,
            ),
          ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final AnalysisSummary summary;
  final AnalysisSummary? previous;
  final bool isDemo;

  const _SummaryCard({
    required this.summary,
    required this.previous,
    required this.isDemo,
  });

  static List<String> lines(AnalysisSummary s) => [
    '${s.pairCount} çift: ${s.foundCount} çiftte rota bulundu, '
        '${s.notFoundCount} çiftte bulunamadı.',
    'Ortalama mesafe farkı: ${_signed(s.averageDistanceDifference, digits: 1)} '
        'metre (erişilebilir − en kısa).',
    'Ortalama engel farkı: ${_signed(s.averageObstacleDifference, digits: 1)} '
        '(erişilebilir − en kısa).',
    'Aynı rotanın çıktığı çift: ${s.sameRouteCount}.',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prev = previous;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isDemo)
                Text(
                  '$demoDataLabel ile üretildi.',
                  style: theme.textTheme.labelLarge,
                ),
              for (final line in lines(summary))
                Text(line, style: theme.textTheme.bodyLarge),
              if (summary.foundCount == 0 && summary.pairCount > 0)
                const StatusLine(
                  kind: StatusKind.warning,
                  text:
                      'Hiçbir çiftte rota bulunamadı; ortalama hesaplanamadı.',
                ),
              if (prev != null) ...[
                const Divider(height: 24),
                Text(
                  'Önceki katsayılarla: ortalama mesafe farkı '
                  '${_signed(prev.averageDistanceDifference, digits: 1)} metre, '
                  'ortalama engel farkı '
                  '${_signed(prev.averageObstacleDifference, digits: 1)}, '
                  'aynı rota ${prev.sameRouteCount}, '
                  'rota bulunamayan ${prev.notFoundCount}.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Satır yüksekliği yazı boyutuna göre büyüyen basit tablo. Yatay
/// kaydırılır; ekran okuyucu tabloyu hücre hücre değil, satır başına bir
/// cümle olarak okur.
class _ScrollTable extends StatelessWidget {
  final List<String> header;
  final List<List<String>> rows;
  final String spokenText;

  /// Vurgulanacak son satır (ör. toplam).
  final bool lastRowIsTotal;

  const _ScrollTable({
    required this.header,
    required this.rows,
    required this.spokenText,
    this.lastRowIsTotal = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final border = theme.colorScheme.outlineVariant;
    Widget cell(String text, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: bold ? FontWeight.w700 : null,
        ),
      ),
    );
    return Semantics(
      container: true,
      label: spokenText,
      child: ExcludeSemantics(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder.all(color: border),
            children: [
              TableRow(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                ),
                children: [for (final h in header) cell(h, bold: true)],
              ),
              for (final (i, row) in rows.indexed)
                TableRow(
                  children: [
                    for (final v in row)
                      cell(v, bold: lastRowIsTotal && i == rows.length - 1),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultTable extends StatelessWidget {
  final RouteAnalysis analysis;
  final bool isDemo;

  const _ResultTable({required this.analysis, required this.isDemo});

  @override
  Widget build(BuildContext context) {
    if (analysis.results.isEmpty) {
      return const StatusLine(
        kind: StatusKind.info,
        text: 'Henüz çift yok. Yukarıdan başlangıç ve hedef ekleyin.',
      );
    }
    final spoken = [
      if (isDemo) '$demoDataLabel.',
      for (final r in analysis.results)
        r.found
            ? '${r.startName} → ${r.targetName}: en kısa '
                  '${_m(r.shortestDistance)} metre, ${r.shortestObstacles} '
                  'engel; erişilebilir ${_m(r.accessibleDistance)} metre, '
                  '${r.accessibleObstacles} engel; mesafe farkı '
                  '${_signed(r.distanceDifference)} metre, engel farkı '
                  '${_signed(r.obstacleDifference)}'
                  '${r.sameRoute ? '; iki algoritma aynı rotayı buldu' : ''}.'
            : '${r.startName} → ${r.targetName}: rota bulunamadı. '
                  '${r.failureMessage}',
    ].join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isDemo)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              demoDataLabel,
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
        _ScrollTable(
          header: const [
            'Başlangıç',
            'Hedef',
            'En kısa mesafe (m)',
            'En kısa engel',
            'Erişilebilir mesafe (m)',
            'Erişilebilir engel',
            'Mesafe farkı (m)',
            'Engel farkı',
            'Rota bulundu mu',
          ],
          rows: [
            for (final r in analysis.results)
              [
                r.startName,
                r.targetName,
                _m(r.shortestDistance),
                '${r.shortestObstacles ?? '—'}',
                _m(r.accessibleDistance),
                '${r.accessibleObstacles ?? '—'}',
                _signed(r.distanceDifference),
                _signed(r.obstacleDifference),
                r.found ? (r.sameRoute ? 'Evet (aynı rota)' : 'Evet') : 'Hayır',
              ],
          ],
          spokenText: spoken,
        ),
        const SizedBox(height: 4),
        Text(
          'Engel sayısı = merdivenli bölüm + bordür + kesintili kılavuz yüzey '
          'bölümü + araç geçişi + dik eğimli bölüm. Farklar "erişilebilir − '
          'en kısa"dır.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}

class _BreakdownSection extends ConsumerWidget {
  final RouteAnalysis analysis;
  final AnalyticsState state;

  const _BreakdownSection({required this.analysis, required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(analyticsControllerProvider.notifier);
    if (analysis.results.isEmpty) {
      return const StatusLine(
        kind: StatusKind.info,
        text: 'Döküm için önce bir çift ekleyin.',
      );
    }
    final index = state.breakdownPair.clamp(0, analysis.results.length - 1);
    final pair = analysis.results[index];
    final route = pair.shortest.found || pair.accessible.found
        ? (state.breakdownKind == RouteKind.shortest
              ? pair.shortest
              : pair.accessible)
        : null;
    final items = route != null && route.found
        ? routeBreakdown(route, state.settings)
        : const <EdgeCostBreakdown>[];
    final graph = ref.watch(routingGraphProvider);
    String name(String id) => graph.nodes[id]?.name ?? id;
    String n(double v) => v.round().toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<int>(
          key: ValueKey('breakdown-$index-${analysis.results.length}'),
          initialValue: index,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Çift'),
          items: [
            for (final (i, r) in analysis.results.indexed)
              DropdownMenuItem(
                value: i,
                child: Text(
                  '${i + 1}. ${r.startName} → ${r.targetName}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (i) => controller.showBreakdown(pair: i),
        ),
        RadioGroup<RouteKind>(
          groupValue: state.breakdownKind,
          onChanged: (k) => controller.showBreakdown(kind: k),
          child: Column(
            children: [
              for (final k in RouteKind.values)
                RadioListTile<RouteKind>(
                  value: k,
                  title: Text(k.label),
                  contentPadding: EdgeInsets.zero,
                ),
            ],
          ),
        ),
        const StatusLine(
          kind: StatusKind.info,
          text:
              'Kalemler seçili katsayılarla hesaplanır. En kısa rota için de '
              'o rotanın erişilebilir maliyeti gösterilir. Hepsi metre '
              'cinsindendir.',
        ),
        const SizedBox(height: 8),
        if (route == null || !route.found)
          StatusLine(
            kind: StatusKind.warning,
            text:
                'Bu rota bulunamadı: ${route?.failureMessage ?? pair.failureMessage}',
          )
        else if (items.isEmpty)
          const StatusLine(
            kind: StatusKind.info,
            text: 'Rotada yol parçası yok.',
          )
        else
          Builder(
            builder: (context) {
              double sum(double Function(EdgeCostBreakdown) f) =>
                  items.fold(0, (a, b) => a + f(b));
              final total = [
                'Toplam',
                n(sum((b) => b.length)),
                n(sum((b) => b.stairs)),
                n(sum((b) => b.curbs)),
                n(sum((b) => b.surface)),
                n(sum((b) => b.vehicle)),
                n(sum((b) => b.slope)),
                n(sum((b) => b.total)),
              ];
              final spoken = [
                for (final b in items)
                  '${b.edge.id}, ${name(b.edge.fromNodeId)} – '
                      '${name(b.edge.toNodeId)}: uzunluk ${n(b.length)}, '
                      'merdiven cezası ${n(b.stairs)}, bordür cezası '
                      '${n(b.curbs)}, yüzey cezası ${n(b.surface)}, araç '
                      'cezası ${n(b.vehicle)}, eğim cezası ${n(b.slope)}, '
                      'toplam ${n(b.total)}.',
                'Rota toplamı ${total.last}, bunun ${total[1]} metresi '
                    'uzunluk.',
              ].join('\n');
              return _ScrollTable(
                header: const [
                  'Kenar',
                  'Uzunluk',
                  'Merdiven cezası',
                  'Bordür cezası',
                  'Yüzey cezası',
                  'Araç cezası',
                  'Eğim cezası',
                  'Toplam',
                ],
                rows: [
                  for (final b in items)
                    [
                      '${b.edge.id}\n${name(b.edge.fromNodeId)} – '
                          '${name(b.edge.toNodeId)}',
                      n(b.length),
                      n(b.stairs),
                      n(b.curbs),
                      n(b.surface),
                      n(b.vehicle),
                      n(b.slope),
                      n(b.total),
                    ],
                  total,
                ],
                spokenText: spoken,
                lastRowIsTotal: true,
              );
            },
          ),
      ],
    );
  }
}

class _ExportButtons extends ConsumerStatefulWidget {
  final RouteAnalysis analysis;
  final CostProfile profile;

  const _ExportButtons({required this.analysis, required this.profile});

  @override
  ConsumerState<_ExportButtons> createState() => _ExportButtonsState();
}

class _ExportButtonsState extends ConsumerState<_ExportButtons> {
  String? _message;
  bool _busy = false;

  Future<void> _export({required bool csv}) async {
    final isDemo = ref.read(campusGraphIsDemoProvider);
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}';
    final fileName =
        'rota_analizi${isDemo ? '_demo' : ''}_$stamp.${csv ? 'csv' : 'json'}';
    final content = csv
        ? analysisToCsv(
            widget.analysis,
            profile: widget.profile,
            isDemoData: isDemo,
          )
        : analysisToJson(
            widget.analysis,
            profile: widget.profile,
            isDemoData: isDemo,
            createdAt: now,
          );
    setState(() => _busy = true);
    final outcome = await ref
        .read(exportServiceProvider)
        .export(
          fileName: fileName,
          mimeType: csv ? 'text/csv' : 'application/json',
          content: content,
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = switch (outcome) {
        ExportOutcome.shared => '$fileName paylaşıldı.',
        ExportOutcome.dismissed => 'Dışa aktarma iptal edildi.',
        ExportOutcome.copiedToClipboard =>
          'Paylaşım bu cihazda desteklenmiyor; $fileName içeriği panoya '
              'kopyalandı.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final empty = widget.analysis.results.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: empty || _busy ? null : () => _export(csv: true),
          icon: const Icon(Icons.table_chart_outlined),
          label: const Text('CSV olarak dışa aktar'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: empty || _busy ? null : () => _export(csv: false),
          icon: const Icon(Icons.data_object),
          label: const Text('JSON olarak dışa aktar'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
        ),
        if (_message != null)
          Semantics(
            liveRegion: true,
            child: StatusLine(kind: StatusKind.good, text: _message!),
          ),
      ],
    );
  }
}
