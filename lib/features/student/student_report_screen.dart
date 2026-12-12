import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/models/obstacle_report.dart';
import '../../backend/reports/report_outbox.dart';
import '../../core/data/campus_graph_provider.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/announcer.dart';
import '../../core/services/service_providers.dart';
import '../../core/widgets/simple_page.dart';
import '../../guidance/haptic_service.dart';
import '../report/report_screen.dart';

/// Öğrenciye gösterilen altı engel türü (sırasıyla) ve kısa adları.
const studentReportCategories = [
  (ReportCategory.roadClosure, 'Yol kapalı'),
  (ReportCategory.excavation, 'Kazı/inşaat'),
  (ReportCategory.parkedVehicle, 'Yolda araç'),
  (ReportCategory.damagedSidewalk, 'Kaldırım bozuk'),
  (ReportCategory.blockedTactile, 'Hissedilebilir yüzey kapalı'),
  (ReportCategory.other, 'Diğer'),
];

String studentCategoryLabel(ReportCategory c) =>
    studentReportCategories.where((e) => e.$1 == c).firstOrNull?.$2 ?? c.label;

enum _Step { category, confirm, describe, done }

/// Öğrencinin engel bildirimi:
/// 1. Tek sütunda altı büyük kategori düğmesi.
/// 2. "Engel bulunduğunuz konuma bildirilecek. Gönderilsin mi?" Evet /
///    Vazgeç. Açıklama isteğe bağlıdır, ayrı "Açıklama ekle" düğmesindedir.
/// 3. Gönderilince sesli onay.
class StudentReportScreen extends ConsumerStatefulWidget {
  const StudentReportScreen({super.key});

  @override
  ConsumerState<StudentReportScreen> createState() =>
      _StudentReportScreenState();
}

class _StudentReportScreenState extends ConsumerState<StudentReportScreen> {
  final _description = TextEditingController();
  _Step _step = _Step.category;
  ReportCategory? _category;
  ReportPlace? _place;
  bool _sending = false;
  String? _result;

  @override
  void initState() {
    super.initState();
    // Konum, kullanıcı kategori seçerken alınır; onay adımı beklemez.
    _locate();
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    final place = await locateForReport(
      ref.read(locationServiceProvider),
      ref.read(campusGraphProvider).requireValue,
    );
    if (mounted) setState(() => _place = place);
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    final place = _place ?? const ReportPlace(problem: 'Konum alınamadı.');
    final report = buildObstacleReport(
      id: ref.read(reportRepositoryProvider).newId(),
      reporterUid: ref.read(currentUserProvider).value?.uid ?? '',
      category: _category!,
      place: place,
      description: _description.text,
    );
    final outcome = await ref
        .read(reportOutboxProvider.notifier)
        .submit(report);
    if (!mounted) return;
    final sent = outcome == SubmitOutcome.sent;
    // Kuyruğa alındıysa (internet yok) bu her zaman açıkça söylenir; demo
    // modunda gönderim yalnızca simüle edilir.
    final message = !sent
        ? reportQueuedMessage
        : ref.read(backendModeProvider).isDemo
        ? reportDemoMessage
        : reportReceivedMessage;
    ref.read(announcerProvider).say(message);
    ref
        .read(hapticServiceProvider)
        .play(sent ? HapticPattern.general : HapticPattern.deviation);
    setState(() {
      _sending = false;
      _result = message;
      _step = _Step.done;
    });
  }

  void _back() {
    switch (_step) {
      case _Step.category || _Step.done:
        context.canPop() ? context.pop() : context.go(AppRoutes.home);
      case _Step.confirm:
        setState(() => _step = _Step.category);
      case _Step.describe:
        setState(() => _step = _Step.confirm);
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = switch (_step) {
      _Step.category => _categoryPage(),
      _Step.confirm => _confirmPage(),
      _Step.describe => _describePage(),
      _Step.done => _donePage(),
    };
    return PopScope(
      canPop: _step == _Step.category || _step == _Step.done,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: page,
    );
  }

  Widget _categoryPage() => SimplePage(
    title: 'Hangi engelle karşılaştın?',
    onBack: _back,
    children: [
      BigButtonColumn(
        buttons: [
          for (final (category, label) in studentReportCategories)
            BigButton(
              label: label,
              icon: categoryIcon(category),
              onPressed: () => setState(() {
                _category = category;
                _step = _Step.confirm;
              }),
            ),
        ],
      ),
    ],
  );

  Widget _confirmPage() {
    final demo = ref.watch(backendModeProvider).isDemo;
    final place = _place;
    final description = _description.text.trim();
    final question = place == null || place.fix != null
        ? 'Engel bulunduğun konuma bildirilecek. Gönderilsin mi?'
        : 'Konumun alınamadı; engel konumsuz bildirilecek. Gönderilsin mi?';
    return SimplePage(
      title: question,
      onBack: _back,
      subtitle: Text(
        [
          'Engel: ${studentCategoryLabel(_category!)}.',
          if (description.isNotEmpty) 'Açıklama: $description.',
          'Adın gönderilmez.',
          if (demo) 'Demo: bildirim simüle edilir, kimseye gitmez.',
        ].join(' '),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      children: [
        Expanded(
          child: BigButtonColumn(
            fill: true,
            buttons: [
              BigButton(
                label: _sending ? 'Gönderiliyor…' : 'Evet, gönder',
                icon: Icons.send,
                tone: BigButtonTone.hero,
                onPressed: _sending ? null : _send,
              ),
              BigButton(
                label: description.isEmpty
                    ? 'Açıklama ekle'
                    : 'Açıklamayı değiştir',
                icon: Icons.edit_note,
                semanticsLabel:
                    'Açıklama ekle. İsteğe bağlı; yazmadan da '
                    'gönderebilirsin.',
                onPressed: _sending
                    ? null
                    : () => setState(() => _step = _Step.describe),
              ),
              BigButton(
                label: 'Vazgeç',
                icon: Icons.close,
                onPressed: _sending
                    ? null
                    : () => context.canPop()
                          ? context.pop()
                          : context.go(AppRoutes.home),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _describePage() => SimplePage(
    title: 'Engeli kısaca anlat (isteğe bağlı).',
    onBack: _back,
    children: [
      TextField(
        controller: _description,
        autofocus: true,
        maxLength: 500,
        minLines: 2,
        maxLines: 5,
        style: Theme.of(context).textTheme.titleLarge,
        decoration: const InputDecoration(
          labelText: 'Açıklama',
          hintText: 'Örneğin: kütüphane önündeki rampa kapalı',
        ),
      ),
      const SizedBox(height: 12),
      BigButton(
        label: 'Tamam',
        icon: Icons.check,
        tone: BigButtonTone.hero,
        semanticsLabel: 'Tamam. Açıklamayı kaydedip onay adımına döner.',
        onPressed: () => setState(() => _step = _Step.confirm),
      ),
    ],
  );

  Widget _donePage() => SimplePage(
    title: _result ?? '',
    onBack: _back,
    children: [
      const Spacer(),
      BigButton(
        label: 'Ana Ekrana Dön',
        icon: Icons.home_outlined,
        tone: BigButtonTone.hero,
        onPressed: () => context.go(AppRoutes.home),
      ),
    ],
  );
}
