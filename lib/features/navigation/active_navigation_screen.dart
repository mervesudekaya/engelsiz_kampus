import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../map/selected_route.dart';
import '../../backend/backend_providers.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/service_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../core/text/turkish_text.dart';
import '../../core/role/student_mode.dart';
import '../../core/services/screen_awake.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/simple_page.dart';
import '../../core/widgets/status_line.dart';
import '../../guidance/guidance_engine.dart';
import '../../guidance/instruction_generator.dart';
import '../../guidance/tts_service.dart';
import '../../location/location_service.dart';
import '../../routing/route_cost.dart';
import '../route_comparison/route_plan.dart';
import '../simulation/route_simulator.dart';
import '../simulation/simulation_panel.dart';

/// Aktif navigasyon: ortada büyük yazıyla mevcut talimat, altında sıradaki
/// talimat, kalan mesafe ve GPS doğruluğu; altta büyük kontrol butonları.
///
/// Ayarlarda simülasyon modu açıksa konum GPS yerine [RouteSimulator]'dan
/// gelir; motor ve ekran aynıdır.
class ActiveNavigationScreen extends ConsumerStatefulWidget {
  final String startId;
  final String targetId;
  final RouteKind kind;

  const ActiveNavigationScreen({
    super.key,
    required this.startId,
    required this.targetId,
    required this.kind,
  });

  @override
  ConsumerState<ActiveNavigationScreen> createState() =>
      _ActiveNavigationScreenState();
}

class _ActiveNavigationScreenState
    extends ConsumerState<ActiveNavigationScreen> {
  GuidanceEngine? _engine;
  RouteSimulator? _simulator;
  SimulatedLocationService? _simulatedLocation;
  LocationAvailability? _locationProblem;
  String? _whereAmIText;
  late final bool _simulation;
  late final TtsService _tts;

  /// Öğrenci sade düzeni görür; gönüllü ve yönetici ayrıntılı düzeni.
  late final bool _student;
  late final ScreenAwake _screenAwake;

  @override
  void initState() {
    super.initState();
    _simulation = ref.read(settingsProvider).simulationMode;
    _tts = ref.read(ttsServiceProvider);
    _student = ref.read(isStudentProvider);
    // Navigasyon boyunca ekran kendiliğinden kapanmasın.
    _screenAwake = ref.read(screenAwakeProvider);
    _screenAwake.keepOn(true);
    // Haritada çizilen rota, yürünen rota olsun (çizim sırasında sağlayıcı
    // değiştirilemez; bir sonraki mikro göreve bırakılır).
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(selectedRouteProvider.notifier)
          .select(widget.startId, widget.targetId, kind: widget.kind);
    });
    _setUp();
  }

  Future<void> _setUp() async {
    final graph = ref.read(routingGraphProvider);
    final settings = ref.read(settingsProvider);
    final start = graph.nodes[widget.startId];
    if (start == null || graph.nodes[widget.targetId] == null) {
      setState(() => _locationProblem = LocationAvailability.unsupported);
      return;
    }

    final LocationService location;
    if (_simulation) {
      location = _simulatedLocation = SimulatedLocationService();
    } else {
      location = ref.read(locationServiceProvider);
      final availability = await location.ensureAvailable();
      if (!mounted) return;
      if (!availability.isAvailable) {
        setState(() => _locationProblem = availability);
        return;
      }
    }

    final costSettings = RouteCostSettings(avoidStairs: settings.avoidStairs);
    final engine = GuidanceEngine(
      graph: graph,
      startNodeId: widget.startId,
      targetNodeId: widget.targetId,
      edgeCost: widget.kind == RouteKind.shortest
          ? (e) => shortestCost(e, costSettings)
          : (e) => accessibleCost(e, costSettings),
      location: location,
      tts: _tts,
      haptics: ref.read(hapticServiceProvider),
    );
    if (_simulatedLocation != null) {
      _simulator = RouteSimulator(
        location: _simulatedLocation!,
        engine: engine,
        startPoint: start.point,
      );
    }
    engine.start();
    setState(() => _engine = engine);
  }

  @override
  void dispose() {
    _screenAwake.keepOn(false);
    _simulator?.dispose();
    final engine = _engine;
    if (engine != null && engine.status != GuidanceStatus.ended) {
      // Ekrandan çıkılınca konuşma kesilir.
      _tts.stopAll();
    }
    engine?.dispose();
    _simulatedLocation?.dispose();
    super.dispose();
  }

  Future<bool> _confirmEndDialog() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Rota bitirilsin mi?'),
          content: const Text(
            'Sesli yönlendirme duracak. Yeniden başlatmak için rotayı '
            'tekrar seçmen gerekir.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Hayır, devam et'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Evet, bitir'),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _confirmEnd() async {
    final engine = _engine!;
    final finished =
        engine.status == GuidanceStatus.arrived ||
        engine.status == GuidanceStatus.noRoute ||
        engine.status == GuidanceStatus.ended;
    var confirmed = finished;
    if (!confirmed) {
      confirmed = _student
          ? await confirmBig(
              context,
              question: 'Rotayı bitirmek istiyor musun?',
              yes: 'Evet, bitir',
              no: 'Hayır, devam et',
              yesIcon: Icons.stop_circle_outlined,
              noIcon: Icons.navigation,
              yesIsDanger: true,
            )
          : await _confirmEndDialog();
    }
    if (!confirmed || !mounted) return;
    _simulator?.pause();
    await engine.end();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Navigasyon sürerken yönetici bir yolu kapatırsa (onaylı engel) motor
    // bunu kapalı sayar; yol kalan rotadaysa yeniden rota hesaplar.
    ref.listen<Set<String>>(closedEdgeIdsProvider, (previous, next) {
      final engine = _engine;
      if (engine == null) return;
      for (final edgeId in next.difference(previous ?? const {})) {
        engine.closeEdge(edgeId);
      }
    });
    final title = _simulation ? 'Navigasyon · Simülasyon' : 'Navigasyon';
    final problem = _locationProblem;
    final engine = _engine;
    if (_student) return _buildStudent(context, problem, engine);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        top: false,
        child: problem != null
            ? _LocationProblemView(problem: problem)
            : engine == null
            ? Center(
                child: Semantics(
                  liveRegion: true,
                  label: 'Konum bekleniyor',
                  child: CircularProgressIndicator(),
                ),
              )
            : ListenableBuilder(
                listenable: engine,
                builder: (context, _) => _buildNavigation(context, engine),
              ),
      ),
    );
  }

  Widget _buildNavigation(BuildContext context, GuidanceEngine engine) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = engine.status;
    final paused = status == GuidanceStatus.paused;
    final next = engine.nextInstruction;
    final fix = engine.lastFix;

    final (statusKind, statusText) = switch (status) {
      GuidanceStatus.arrived => (StatusKind.good, 'Hedefe yaklaştın.'),
      GuidanceStatus.noRoute => (StatusKind.warning, 'Rota bulunamadı.'),
      GuidanceStatus.paused => (StatusKind.info, 'Navigasyon duraklatıldı.'),
      GuidanceStatus.ended => (StatusKind.info, 'Rota sonlandırıldı.'),
      _ when engine.isOffRoute => (
        StatusKind.warning,
        engine.reroutePending
            ? 'Rotadan çıktın. Yeni rota birazdan hesaplanacak.'
            : 'Rotadan çıktın.',
      ),
      _ => (StatusKind.good, 'Rotadasın.'),
    };

    final accuracy = fix?.accuracyMeters;
    final accuracyText = accuracy == null
        ? 'GPS doğruluğu: bilinmiyor'
        : 'GPS doğruluğu: ±${accuracy.round()} metre '
              '(${engine.isAccuracyLow || accuracy > engine.config.maxAccuracyMeters ? 'zayıf' : 'iyi'})';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        StatusLine(
          kind: statusKind,
          text: statusText,
          style: theme.textTheme.titleMedium,
        ),
        if (engine.isAccuracyLow)
          const StatusLine(
            kind: StatusKind.warning,
            icon: Icons.gps_not_fixed,
            text: 'Konum doğruluğu düşük; talimatlar gecikebilir.',
          ),
        const SizedBox(height: 8),
        Card(
          color: scheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Semantics(
              container: true,
              label: 'Mevcut talimat: ${engine.currentInstruction}',
              excludeSemantics: true,
              child: Text(
                engine.currentInstruction,
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: scheme.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        if (next != null) ...[
          const SizedBox(height: 8),
          StatusLine(
            kind: StatusKind.info,
            icon: Icons.arrow_forward,
            text: 'Sıradaki: $next',
            style: theme.textTheme.titleLarge,
          ),
        ],
        StatusLine(
          kind: StatusKind.info,
          icon: Icons.straighten,
          text: 'Kalan mesafe: ${formatMeters(engine.remainingMeters)}',
          style: theme.textTheme.titleMedium,
        ),
        StatusLine(
          kind: engine.isAccuracyLow ? StatusKind.warning : StatusKind.info,
          icon: Icons.gps_fixed,
          text: accuracyText,
          style: theme.textTheme.titleMedium,
        ),
        if (_whereAmIText != null) ...[
          const SizedBox(height: 8),
          StatusLine(
            kind: StatusKind.info,
            icon: Icons.my_location,
            text: _whereAmIText!,
          ),
        ],
        const SizedBox(height: 16),
        _BigButtonGrid(
          children: [
            _BigButton(
              label: 'Tekrar Dinle',
              icon: Icons.replay,
              onPressed: engine.repeatInstruction,
            ),
            _BigButton(
              label: 'Neredeyim?',
              icon: Icons.my_location,
              onPressed: () =>
                  setState(() => _whereAmIText = engine.whereAmI().text),
            ),
            _BigButton(
              label: paused ? 'Devam' : 'Duraklat',
              icon: paused ? Icons.play_arrow : Icons.pause,
              onPressed: status == GuidanceStatus.navigating
                  ? engine.pause
                  : paused
                  ? engine.resume
                  : null,
            ),
            _BigButton(
              label: 'Rotayı Bitir',
              icon: Icons.stop_circle_outlined,
              onPressed: _confirmEnd,
              destructive: true,
            ),
          ],
        ),
        if (_simulator != null) ...[
          const SizedBox(height: 16),
          SimulationPanel(simulator: _simulator!),
        ],
        const SizedBox(height: 16),
        Text(
          'Bu uygulama beyaz baston veya refakatçinin yerine geçmez; GPS '
          'hatalı olabilir.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

extension on _ActiveNavigationScreenState {
  /// Talimat ve hedefe kalan mesafe tek cümlede: ayrı "kalan mesafe" satırı
  /// yoktur.
  String _instructionWithRemaining(GuidanceEngine engine) {
    final instruction = engine.currentInstruction;
    if (engine.status != GuidanceStatus.navigating &&
        engine.status != GuidanceStatus.paused) {
      return instruction;
    }
    final remaining = engine.remainingMeters;
    if (remaining <= 0) return instruction;
    return '$instruction Hedefe ${formatMeters(remaining)} kaldı.';
  }

  /// Öğrenci düzeni: üst 2/3 tek dev "Tekrar Dinle" düğmesi (üzerinde
  /// talimat büyük yazıyla), altta "Neredeyim?" ve "Yardım İste", en altta
  /// "Rotayı Bitir". Harita, ilerleme çubuğu, kalan süre yok.
  Widget _buildStudent(
    BuildContext context,
    LocationAvailability? problem,
    GuidanceEngine? engine,
  ) {
    if (problem != null) {
      return SimplePage(
        title: 'Navigasyon başlatılamadı. ${problem.message}',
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
    if (engine == null) {
      return const SimplePage(
        title: 'Navigasyon hazırlanıyor, konum bekleniyor…',
        showBack: false,
        children: [Spacer()],
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmEnd();
      },
      child: ListenableBuilder(
        listenable: engine,
        builder: (context, _) {
          final text = _instructionWithRemaining(engine);
          final where = BigButton(
            label: 'Neredeyim?',
            icon: Icons.my_location,
            vertical: true,
            semanticsLabel: 'Neredeyim? Konumunu sesli duy.',
            onPressed: engine.whereAmI,
          );
          final help = BigButton(
            label: 'Yardım İste',
            icon: Icons.support_agent,
            vertical: true,
            semanticsLabel:
                'Yardım iste. Rota devam ederken gönüllüden '
                'yardım iste.',
            onPressed: () => context.push(AppRoutes.help),
          );
          // Büyük yazıda "Yardım İste" kaydırmadan ulaşılabilsin diye
          // ekranın altına sabitlenir.
          final large = isLargeText(context);
          final children = <Widget>[
            Expanded(
              flex: 2,
              child: _RepeatButton(
                instruction: text,
                onPressed: () => _tts.speak(
                  text,
                  priority: SpeechPriority.turn,
                  force: true,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (large)
              where
            else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: where),
                    const SizedBox(width: 12),
                    Expanded(child: help),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            BigButton(
              label: 'Rotayı Bitir',
              icon: Icons.stop_circle_outlined,
              tone: BigButtonTone.danger,
              semanticsLabel: engine.status == GuidanceStatus.arrived
                  ? 'Rotayı bitir. Hedefe vardın.'
                  : 'Rotayı bitir. Önce onay sorulur.',
              onPressed: _confirmEnd,
            ),
          ];
          return SimplePage(
            title: _simulation ? 'Navigasyon · Simülasyon' : 'Navigasyon',
            onBack: _confirmEnd,
            fill: _simulator == null,
            pinned: large ? help : null,
            children: _simulator == null
                ? children
                : [
                    SizedBox(
                      height: MediaQuery.sizeOf(context).height * 0.4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [children.first],
                      ),
                    ),
                    ...children.skip(1),
                    const SizedBox(height: 16),
                    SimulationPanel(simulator: _simulator!),
                  ],
          );
        },
      ),
    );
  }
}

/// Ekranın üst 2/3'ünü kaplayan "Tekrar Dinle" düğmesi; üzerinde mevcut
/// talimat büyük yazıyla (az gören kullanıcı için).
class _RepeatButton extends StatelessWidget {
  final String instruction;
  final VoidCallback onPressed;

  const _RepeatButton({required this.instruction, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final design = AppDesign.of(context);
    final radius = BorderRadius.circular(AppRadius.card);
    return Semantics(
      button: true,
      label: 'Tekrar dinle. Mevcut talimat: $instruction',
      onTap: onPressed,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: design.heroGradient,
          borderRadius: radius,
          boxShadow: design.cardShadow,
          border: design.heroBorder == BorderSide.none
              ? null
              : Border.fromBorderSide(design.heroBorder),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Padding(
              padding: EdgeInsets.all(
                isLargeText(context) ? AppSpace.s2 : AppSpace.s3,
              ),
              // Düğmenin adı üstte (uzun talimatta ekranın dışında kalmasın),
              // talimat altında büyük yazıyla.
              child: clampLargeText(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.replay, size: 36, color: design.onHero),
                        const SizedBox(width: AppSpace.s1),
                        Flexible(
                          child: Text(
                            'Tekrar Dinle',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: design.onHero,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s2),
                    // Uzun sözcükler ("noktasından") dar ekranda bölünmesin:
                    // talimat başlıktan biraz daha az büyür.
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.4,
                      child: Text(
                        instruction,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: design.onHero,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Butonları dar ekranda alt alta, genişte ikişerli dizer.
class _BigButtonGrid extends StatelessWidget {
  final List<Widget> children;

  const _BigButtonGrid({required this.children});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns =
            constraints.maxWidth >= 360 &&
            MediaQuery.textScalerOf(context).scale(1) <= 1.3;
        if (!twoColumns) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final child in children)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: child,
                ),
            ],
          );
        }
        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += 2) {
          rows.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: children[i]),
                    const SizedBox(width: 10),
                    Expanded(
                      child: i + 1 < children.length
                          ? children[i + 1]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }
}

class _BigButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool destructive;

  const _BigButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(80),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        backgroundColor: destructive ? scheme.error : null,
        foregroundColor: destructive ? scheme.onError : null,
        textStyle: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32),
          const SizedBox(height: 6),
          Text(label, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

/// Konum alınamadığında: nedeni ve yapılabilecekler.
class _LocationProblemView extends StatelessWidget {
  final LocationAvailability problem;

  const _LocationProblemView({required this.problem});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Semantics(
          liveRegion: true,
          child: StatusLine(
            kind: StatusKind.warning,
            icon: Icons.location_off,
            text: 'Aktif navigasyon başlatılamadı',
            style: theme.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 8),
        Text(problem.message, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 8),
        Text(
          'Aktif navigasyon konum olmadan çalışamaz. Rotanın adımlarını '
          'listeden takip edebilir ya da Ayarlar\'dan simülasyon modunu '
          'açarak deneyebilirsin.',
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.home),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          child: const Text('Rota adımlarına dön'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => context.push(AppRoutes.settings),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
          ),
          child: const Text('Ayarları aç'),
        ),
      ],
    );
  }
}
