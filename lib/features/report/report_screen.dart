import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/models/obstacle_report.dart';
import '../../backend/reports/report_outbox.dart';
import '../../core/data/campus_graph_provider.dart';
import '../../core/services/service_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/tab_widgets.dart';
import '../../core/widgets/accessible_dialog.dart';
import '../../core/widgets/status_line.dart';
import '../../guidance/haptic_service.dart';
import '../../guidance/tts_service.dart';
import '../../guidance/where_am_i.dart';
import '../../location/location_service.dart';
import '../../models/campus_graph.dart';

/// Gönderim sonrası okunan onay.
const reportReceivedMessage =
    'Bildirimin alındı, kontrol edildikten sonra rotalara yansıyacak.';

/// Demo modunda gönderim sonrası okunan onay: bildirim kimseye gitmez,
/// gerçek işlem izlenimi verilmez.
const reportDemoMessage = 'Demo: bildirim simüle edildi. Kimseye gönderilmedi.';

const reportQueuedMessage =
    'İnternet bağlantısı yok. Bildirimin bu '
    'telefonda bekliyor ve henüz gönderilmedi. Bağlantı gelince "Şimdi '
    'tekrar dene"ye bas.';

/// Konum bu doğruluktan kötüyse yol parçası tahmin edilmez.
const _edgeMaxAccuracy = 30.0;

/// Yol parçası bu mesafeden uzaksa bildirime eklenmez.
const _edgeMaxDistance = 40.0;

IconData categoryIcon(ReportCategory c) => switch (c) {
  ReportCategory.roadClosure => Icons.block,
  ReportCategory.excavation => Icons.construction,
  ReportCategory.parkedVehicle => Icons.directions_car,
  ReportCategory.damagedSidewalk => Icons.broken_image_outlined,
  ReportCategory.blockedTactile => Icons.texture,
  ReportCategory.unusableRamp => Icons.accessible_forward,
  ReportCategory.other => Icons.more_horiz,
};

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  final _description = TextEditingController();
  ReportCategory? _category;
  LocationFix? _fix;
  NearestEdge? _edge;
  String? _locationProblem;
  bool _locating = false;
  bool _sending = false;
  String? _result;
  bool _resultIsWarning = false;

  @override
  void initState() {
    super.initState();
    _locate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(reportOutboxProvider).isNotEmpty) {
        ref.read(reportOutboxProvider.notifier).retryAll();
      }
    });
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _locationProblem = null;
    });
    final location = ref.read(locationServiceProvider);
    final availability = await location.ensureAvailable();
    LocationFix? fix;
    if (availability.isAvailable) fix = await location.currentFix();
    if (!mounted) return;
    final graph = ref.read(campusGraphProvider).requireValue;
    NearestEdge? edge;
    if (fix != null && fix.isAccurate(_edgeMaxAccuracy)) {
      final nearest = nearestEdge(graph, fix.point);
      if (nearest != null && nearest.distanceMeters <= _edgeMaxDistance) {
        edge = nearest;
      }
    }
    setState(() {
      _locating = false;
      _fix = fix;
      _edge = edge;
      _locationProblem = !availability.isAvailable
          ? availability.message
          : fix == null
          ? 'Konum alınamadı. Bildirimi konumsuz gönderebilirsin; '
                'açıklamaya yeri yazman yardımcı olur.'
          : null;
    });
  }

  String get _locationSummary {
    final fix = _fix;
    if (fix == null) return 'Konum: gönderilmeyecek (alınamadı).';
    final accuracy = fix.accuracyMeters;
    return 'Konum: ${accuracy == null ? 'doğruluğu bilinmiyor' : '±${accuracy.round()} metre doğrulukla alındı'}.';
  }

  String get _edgeSummary {
    final edge = _edge;
    if (edge == null) {
      return 'En yakın yol: belirlenemedi${_fix != null ? ' (konum yeterince kesin değil ya da kayıtlı bir yola uzak)' : ''}.';
    }
    return 'En yakın yol: ${edge.label} (yaklaşık '
        '${edge.distanceMeters.round()} metre).';
  }

  ObstacleReport _buildReport() {
    final description = _description.text.trim();
    final fix = _fix;
    final edge = _edge;
    return ObstacleReport(
      id: ref.read(reportRepositoryProvider).newId(),
      reporterUid: ref.read(currentUserProvider).value?.uid ?? '',
      category: _category!,
      description: description.isEmpty ? null : description,
      latitude: fix?.point.latitude,
      longitude: fix?.point.longitude,
      accuracyMeters: fix?.accuracyMeters,
      edgeId: edge?.edge.id,
      edgeLabel: edge?.label,
      distanceToEdgeMeters: edge?.distanceMeters,
      createdAt: DateTime.now(),
    );
  }

  /// Göndermeden önce hangi verinin gideceğini söyler.
  Future<bool> _confirm() async {
    final demo = ref.read(backendModeProvider).isDemo;
    final description = _description.text.trim();
    final lines = [
      'Kategori: ${_category!.label}.',
      'Açıklama: ${description.isEmpty ? 'yok' : description}.',
      if (_fix != null)
        '$_locationSummary Koordinatlar: '
            '${_fix!.point.latitude.toStringAsFixed(5)}, '
            '${_fix!.point.longitude.toStringAsFixed(5)}.'
      else
        _locationSummary,
      _edgeSummary,
      'Gönderim zamanı.',
      'Anonim kullanıcı kimliğin. Adın, telefon numaran veya e-posta '
          'adresin gönderilmez.',
    ];
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AccessibleDialog(
        title: 'Şu bilgiler gönderilecek',
        content: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('• $line'),
            ),
          const SizedBox(height: 6),
          Text(
            demo
                ? 'Demo: bu bilgiler telefondan çıkmaz, kimseye gönderilmez.'
                : 'Bildirim önce bir yönetici tarafından kontrol edilir; '
                      'rotalar hemen değişmez.',
          ),
        ],
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Gönder'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _send() async {
    if (_category == null) {
      setState(() {
        _result = 'Önce bir engel türü seç.';
        _resultIsWarning = true;
      });
      return;
    }
    if (!await _confirm() || !mounted) return;
    setState(() => _sending = true);
    final outcome = await ref
        .read(reportOutboxProvider.notifier)
        .submit(_buildReport());
    if (!mounted) return;
    final sent = outcome == SubmitOutcome.sent;
    // Kuyruğa alındıysa (internet yok) bu her zaman açıkça söylenir; demo
    // modunda gönderim yalnızca simüle edilir.
    final message = !sent
        ? reportQueuedMessage
        : ref.read(backendModeProvider).isDemo
        ? reportDemoMessage
        : reportReceivedMessage;
    ref
        .read(ttsServiceProvider)
        .speak(message, priority: SpeechPriority.turn, force: true);
    ref
        .read(hapticServiceProvider)
        .play(sent ? HapticPattern.general : HapticPattern.deviation);
    setState(() {
      _sending = false;
      _result = message;
      _resultIsWarning = !sent;
      if (sent) {
        _category = null;
        _description.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final demo = ref.watch(backendModeProvider).isDemo;
    final queued = ref.watch(reportOutboxProvider);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.s2,
            AppSpace.s2,
            AppSpace.s2,
            AppSpace.s3,
          ),
          children: [
            const TabPageTitle('Engel Bildir'),
            const SizedBox(height: AppSpace.s1),
            if (demo)
              const StatusLine(
                kind: StatusKind.info,
                icon: Icons.science_outlined,
                text: 'Demo: bildirim simüle edilir, kimseye gitmez.',
              ),
            if (queued.isNotEmpty) _OutboxCard(count: queued.length),
            if (_result != null) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: StatusLine(
                      kind: _resultIsWarning
                          ? StatusKind.warning
                          : StatusKind.good,
                      icon: _resultIsWarning
                          ? Icons.cloud_off
                          : Icons.check_circle_outline,
                      text: _result!,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
              ),
            ],
            const SectionHeader('Engel türü'),
            _CategoryGrid(
              selected: _category,
              onSelected: (category) => setState(() => _category = category),
            ),
            const SectionHeader('Açıklama (isteğe bağlı)'),
            TextField(
              controller: _description,
              maxLength: 500,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Açıklama',
                hintText:
                    'Örneğin: kütüphane önündeki rampa kazı nedeniyle '
                    'kapalı',
              ),
            ),
            const SectionHeader('Konum'),
            if (_locating)
              const StatusLine(
                kind: StatusKind.info,
                icon: Icons.gps_not_fixed,
                text: 'Konum alınıyor…',
              )
            else ...[
              StatusLine(
                kind: _fix == null ? StatusKind.warning : StatusKind.info,
                icon: Icons.my_location,
                text: _locationProblem ?? _locationSummary,
              ),
              StatusLine(
                kind: _edge == null ? StatusKind.warning : StatusKind.info,
                icon: Icons.alt_route,
                text: _edgeSummary,
              ),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _locating ? null : _locate,
              icon: const Icon(Icons.refresh),
              label: const Text('Konumu yenile'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: const Icon(Icons.send),
              label: Text(_sending ? 'Gönderiliyor…' : 'Bildirimi gönder'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(72),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Bildirimin bir yönetici tarafından kontrol edilmeden rotalar '
              'değişmez.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Engel türleri: iki sütunlu büyük kartlar (ikon üstte, yazı altta).
/// Çok büyük yazıda kartlar sığmazsa tek sütuna geçilir.
class _CategoryGrid extends StatelessWidget {
  final ReportCategory? selected;
  final ValueChanged<ReportCategory> onSelected;

  const _CategoryGrid({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    const gap = AppSpace.s1;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth / textScale >= 150;
        final width = twoColumns
            ? (constraints.maxWidth - gap) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final category in ReportCategory.values)
              SizedBox(
                width: width,
                child: _CategoryCard(
                  category: category,
                  selected: selected == category,
                  onPressed: () => onSelected(category),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final ReportCategory category;
  final bool selected;
  final VoidCallback onPressed;

  const _CategoryCard({
    required this.category,
    required this.selected,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = selected ? scheme.onPrimary : scheme.onSurface;
    final child = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          selected ? Icons.check_circle : categoryIcon(category),
          size: 36,
          color: selected ? foreground : scheme.primary,
        ),
        const SizedBox(height: AppSpace.s1),
        Text(
          selected ? '${category.label} (seçili)' : category.label,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
        ),
      ],
    );
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(104)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
      ),
    );
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: selected
          ? FilledButton(onPressed: onPressed, style: style, child: child)
          : OutlinedButton(
              onPressed: onPressed,
              style: style.copyWith(
                backgroundColor: WidgetStatePropertyAll(
                  scheme.surfaceContainerLow,
                ),
              ),
              child: child,
            ),
    );
  }
}

/// Gönderilememiş bildirimleri açıkça gösterir.
class _OutboxCard extends ConsumerStatefulWidget {
  final int count;

  const _OutboxCard({required this.count});

  @override
  ConsumerState<_OutboxCard> createState() => _OutboxCardState();
}

class _OutboxCardState extends ConsumerState<_OutboxCard> {
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    final sent = await ref.read(reportOutboxProvider.notifier).retryAll();
    if (!mounted) return;
    setState(() => _retrying = false);
    if (sent > 0) {
      ref
          .read(ttsServiceProvider)
          .speak(
            '$sent bildirim gönderildi. $reportReceivedMessage',
            priority: SpeechPriority.turn,
            force: true,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StatusLine(
              kind: StatusKind.warning,
              icon: Icons.cloud_off,
              text:
                  '${widget.count} bildirim GÖNDERİLMEDİ, bu telefonda '
                  'bekliyor.',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _retrying ? null : _retry,
              icon: const Icon(Icons.sync),
              label: Text(_retrying ? 'Deneniyor…' : 'Şimdi tekrar dene'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bildirime eklenecek konum ve en yakın yol parçası.
class ReportPlace {
  final LocationFix? fix;
  final NearestEdge? edge;

  /// Konum alınamadıysa nedeni.
  final String? problem;

  const ReportPlace({this.fix, this.edge, this.problem});
}

/// Bildirim için konumu alır; yeterince kesinse en yakın yol parçasını
/// bulur (Engel Bildir sekmesiyle aynı kurallar).
Future<ReportPlace> locateForReport(
  LocationService location,
  CampusGraph graph,
) async {
  final availability = await location.ensureAvailable();
  if (!availability.isAvailable) {
    return ReportPlace(problem: availability.message);
  }
  final fix = await location.currentFix();
  if (fix == null) {
    return const ReportPlace(problem: 'Konum alınamadı.');
  }
  NearestEdge? edge;
  if (fix.isAccurate(_edgeMaxAccuracy)) {
    final nearest = nearestEdge(graph, fix.point);
    if (nearest != null && nearest.distanceMeters <= _edgeMaxDistance) {
      edge = nearest;
    }
  }
  return ReportPlace(fix: fix, edge: edge);
}

/// Gönderilecek bildirim.
ObstacleReport buildObstacleReport({
  required String id,
  required String reporterUid,
  required ReportCategory category,
  required ReportPlace place,
  String? description,
}) {
  final text = description?.trim() ?? '';
  return ObstacleReport(
    id: id,
    reporterUid: reporterUid,
    category: category,
    description: text.isEmpty ? null : text,
    latitude: place.fix?.point.latitude,
    longitude: place.fix?.point.longitude,
    accuracyMeters: place.fix?.accuracyMeters,
    edgeId: place.edge?.edge.id,
    edgeLabel: place.edge?.label,
    distanceToEdgeMeters: place.edge?.distanceMeters,
    createdAt: DateTime.now(),
  );
}
