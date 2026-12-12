import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/campus_graph_provider.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/service_providers.dart';
import '../../guidance/where_am_i.dart';
import '../../core/text/turkish_text.dart';
import '../../core/role/student_mode.dart';
import '../../core/widgets/simple_page.dart';
import '../../core/widgets/status_line.dart';
import '../home/home_providers.dart';
import '../map/selected_route.dart';
import '../../models/campus_node.dart';

/// Konum seçme ekranı. İki modda çalışır:
/// - [targetId] null ise hedef seçilir,
/// - doluysa o hedef için başlangıç noktası seçilir (GPS sonraki aşamada).
///
/// Yalnızca bina girişleri ve duraklar listelenir; kavşaklar hedef değildir.
class LocationPickerScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const LocationPickerScreen.target({super.key}) : targetId = null;

  const LocationPickerScreen.start({super.key, required String this.targetId});

  @override
  ConsumerState<LocationPickerScreen> createState() =>
      _LocationPickerScreenState();
}

class _LocationPickerScreenState extends ConsumerState<LocationPickerScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  bool get _pickingTarget => widget.targetId == null;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Rota oluşturulan hedef, ana sayfadaki "Son hedefler"e eklenir; rota
  /// Harita sekmesinde gösterilmek üzere seçili rota olur.
  void _rememberTarget(String startId) {
    ref.read(recentTargetsProvider.notifier).add(widget.targetId!);
    ref.read(selectedRouteProvider.notifier).select(startId, widget.targetId!);
  }

  void _onSelected(CampusNode node) {
    if (ref.read(isStudentProvider)) {
      // Öğrenci: karşılaştırma yerine doğrudan erişilebilir rota özeti.
      context.pushReplacement(
        _pickingTarget
            ? AppRoutes.routeFoundFor(node.id)
            : AppRoutes.routeFoundFor(widget.targetId!, startId: node.id),
      );
      return;
    }
    if (_pickingTarget) {
      context.push(AppRoutes.pickStartFor(node.id));
    } else {
      _rememberTarget(node.id);
      context.push(AppRoutes.compareRoute(node.id, widget.targetId!));
    }
  }

  bool _locating = false;
  String? _gpsMessage;

  /// Başlangıç noktasını GPS ile bulur. Konum izni yoksa, GPS kapalıysa
  /// veya doğruluk yetersizse nedenini yazar; liste her durumda kullanılabilir.
  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;
      _gpsMessage = null;
    });
    final location = ref.read(locationServiceProvider);
    final graph = ref.read(campusGraphProvider).requireValue;
    final availability = await location.ensureAvailable();
    if (!mounted) return;
    if (!availability.isAvailable) {
      setState(() {
        _locating = false;
        _gpsMessage = availability.message;
      });
      return;
    }
    final fix = await location.currentFix();
    if (!mounted) return;
    final result = startNodeFromFix(fix, describeWhereAmI(graph, fix));
    setState(() {
      _locating = false;
      _gpsMessage = result.nodeId == null ? result.message : null;
    });
    final nodeId = result.nodeId;
    if (nodeId != null && nodeId != widget.targetId) {
      _rememberTarget(nodeId);
      context.push(AppRoutes.compareRoute(nodeId, widget.targetId!));
    } else if (nodeId != null) {
      setState(
        () => _gpsMessage = 'Zaten hedefin yakınındasın. ${result.message}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final graph = ref.watch(campusGraphProvider).requireValue;
    final theme = Theme.of(context);
    final target = _pickingTarget ? null : graph.nodes[widget.targetId];

    if (!_pickingTarget && target == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Başlangıç noktası')),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: StatusLine(
            kind: StatusKind.warning,
            text:
                'Seçilen hedef kampüs haritasında bulunamadı. Geri dönüp '
                'yeniden hedef seç.',
          ),
        ),
      );
    }

    final candidates =
        graph.nodes.values
            .where(
              (n) => n.type == NodeType.entrance || n.type == NodeType.stop,
            )
            .where((n) => n.id != widget.targetId)
            .where((n) => matchesSearch(n.name, _query))
            .toList()
          ..sort(
            (a, b) =>
                normalizeForSearch(a.name)
                    .compareTo(normalizeForSearch(b.name)),
          );
    final student = ref.watch(isStudentProvider);
    // En çok gidilen 5 yer (bu telefonda), arama yokken en üstte.
    ref.watch(targetVisitsProvider);
    final popular = _pickingTarget && _query.isEmpty
        ? [
            for (final id
                in ref
                    .watch(targetVisitsProvider.notifier)
                    .top(5, (id) => candidates.any((n) => n.id == id)))
              graph.nodes[id]!,
          ]
        : const <CampusNode>[];
    final rest = candidates.where((n) => !popular.contains(n));
    final entrances = rest.where((n) => n.type == NodeType.entrance).toList();
    final stops = rest.where((n) => n.type == NodeType.stop).toList();

    final question = _pickingTarget
        ? 'Nereye gitmek istiyorsun?'
        : 'Nereden başlıyorsun?';

    final items = <Widget>[
      if (target != null && !student) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusLine(
                  kind: StatusKind.info,
                  icon: Icons.flag_outlined,
                  text: 'Hedef: ${target.name}',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Konumunu GPS ile bulabilir ya da bulunduğun '
                  'yeri aşağıdaki listeden seçebilirsin.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _locating ? null : _useMyLocation,
                  icon: const Icon(Icons.my_location),
                  label: Text(
                    _locating ? 'Konum alınıyor…' : 'Konumumu başlangıç yap',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                ),
                if (_gpsMessage != null) ...[
                  const SizedBox(height: 8),
                  Semantics(
                    liveRegion: true,
                    child: StatusLine(
                      kind: StatusKind.warning,
                      icon: Icons.location_off,
                      text: _gpsMessage!,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
      if (!student) ...[
        Semantics(
          header: true,
          child: Text(question, style: theme.textTheme.headlineSmall),
        ),
        const SizedBox(height: 12),
      ],
      // Liste açılınca odak başlıkta kalır, klavye kendiliğinden açılmaz:
      // ekran okuyucu önce sayfanın amacını okur.
      TextField(
        autofocus: false,
        controller: _searchController,
        onChanged: (value) => setState(() => _query = value),
        textInputAction: TextInputAction.search,
        style: theme.textTheme.titleLarge,
        decoration: InputDecoration(
          // En az 64 dp yükseklik (öğrenci ekranlarındaki kural).
          constraints: const BoxConstraints(minHeight: 64),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 20,
          ),
          labelText: _pickingTarget
              ? 'Hedef adı yazarak ara'
              : 'Yer adı yazarak ara',
          hintText: 'Örneğin: kütüphane',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Aramayı temizle',
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                ),
        ),
      ),
      const SizedBox(height: 8),
      Semantics(
        liveRegion: true,
        child: Text(
          candidates.isEmpty
              ? 'Aramana uyan konum yok.'
              : '${candidates.length} konum listeleniyor.',
          style: theme.textTheme.bodyMedium,
        ),
      ),
      if (popular.isNotEmpty) ...[
        const SectionHeader('En çok gidilen yerler'),
        for (final node in popular) _tile(node, target),
      ],
      if (entrances.isNotEmpty) ...[
        const SectionHeader('Bina girişleri'),
        for (final node in entrances) _tile(node, target),
      ],
      if (stops.isNotEmpty) ...[
        const SectionHeader('Duraklar'),
        for (final node in stops) _tile(node, target),
      ],
    ];

    if (student) {
      return SimplePage(
        title: target == null ? question : '${target.name}: $question',
        fill: false,
        children: items,
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(_pickingTarget ? 'Hedef seç' : 'Başlangıç noktası'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: items,
        ),
      ),
    );
  }

  Widget _tile(CampusNode node, CampusNode? target) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: _LocationTile(
      node: node,
      actionLabel: target == null
          ? '${node.name}: hedef olarak seç'
          : '${node.name} noktasından ${target.name} noktasına rota oluştur',
      onTap: () => _onSelected(node),
    ),
  );
}

class _LocationTile extends StatelessWidget {
  final CampusNode node;
  final String actionLabel;
  final VoidCallback onTap;

  const _LocationTile({
    required this.node,
    required this.actionLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isEntrance = node.type == NodeType.entrance;
    final accessibility = !isEntrance
        ? null
        : node.isAccessibleEntrance
        ? 'Erişilebilir giriş'
        : 'Giriş erişilebilir olarak işaretlenmemiş';
    final landmark = node.landmark;

    final semanticsLabel = [
      actionLabel,
      ?accessibility,
      if (landmark != null && landmark.isNotEmpty) 'Yer işareti: $landmark',
    ].join('. ');

    return Semantics(
      button: true,
      label: semanticsLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    isEntrance
                        ? Icons.meeting_room_outlined
                        : Icons.directions_bus,
                    size: 30,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          node.name,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (landmark != null && landmark.isNotEmpty)
                          Text(
                            landmark,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        if (accessibility != null)
                          StatusLine(
                            kind: node.isAccessibleEntrance
                                ? StatusKind.good
                                : StatusKind.warning,
                            icon: node.isAccessibleEntrance
                                ? Icons.accessible
                                : null,
                            text: accessibility,
                            style: theme.textTheme.bodyMedium,
                          ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
