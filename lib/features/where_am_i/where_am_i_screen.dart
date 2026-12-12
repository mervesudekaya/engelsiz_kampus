import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/campus_graph_provider.dart';
import '../../core/services/service_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../core/widgets/status_line.dart';
import '../../guidance/tts_service.dart';
import '../../guidance/where_am_i.dart';

/// "Neredeyim?": konumu alır, en yakın kayıtlı düğümü, yaklaşık mesafeyi
/// ve yer işaretini ekranda gösterir ve sesli söyler. Doğruluk düşükse
/// kesin konuşmaz.
class WhereAmIScreen extends ConsumerStatefulWidget {
  const WhereAmIScreen({super.key});

  @override
  ConsumerState<WhereAmIScreen> createState() => _WhereAmIScreenState();
}

class _WhereAmIScreenState extends ConsumerState<WhereAmIScreen> {
  bool _loading = false;
  String? _answer;
  bool _warning = false;
  late final TtsService _tts;

  @override
  void initState() {
    super.initState();
    _tts = ref.read(ttsServiceProvider);
    if (!ref.read(settingsProvider).simulationMode) _locate();
  }

  Future<void> _locate() async {
    setState(() {
      _loading = true;
      _answer = null;
    });
    final location = ref.read(locationServiceProvider);
    final graph = ref.read(campusGraphProvider).requireValue;
    final availability = await location.ensureAvailable();
    if (!mounted) return;
    final String text;
    final bool warning;
    if (!availability.isAvailable) {
      text = availability.message;
      warning = true;
    } else {
      final fix = await location.currentFix();
      if (!mounted) return;
      final answer = describeWhereAmI(graph, fix);
      text = answer.text;
      warning = !answer.reliable;
    }
    _tts.speak(text, priority: SpeechPriority.info, force: true);
    setState(() {
      _loading = false;
      _answer = text;
      _warning = warning;
    });
  }

  @override
  void dispose() {
    _tts.stopAll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final simulation = ref.watch(settingsProvider).simulationMode;
    final answer = _answer;
    return Scaffold(
      appBar: AppBar(title: const Text('Neredeyim?')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (simulation)
              const StatusLine(
                kind: StatusKind.info,
                icon: Icons.science_outlined,
                text:
                    'Simülasyon modu açık. Simüle konumla "Neredeyim?" '
                    'aktif navigasyon ekranındaki butonla denenebilir. Bu '
                    'ekran gerçek GPS kullanır.',
              ),
            if (_loading)
              Semantics(
                liveRegion: true,
                label: 'Konumunuz alınıyor',
                child: const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
            if (answer != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Semantics(
                    liveRegion: true,
                    child: StatusLine(
                      kind: _warning ? StatusKind.warning : StatusKind.info,
                      icon: Icons.my_location,
                      text: answer,
                      style: theme.textTheme.headlineSmall,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _loading ? null : _locate,
              icon: const Icon(Icons.refresh),
              label: Text(answer == null ? 'Konumumu bul' : 'Yeniden sor'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(72),
              ),
            ),
            if (answer != null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _tts.speak(
                  answer,
                  priority: SpeechPriority.info,
                  force: true,
                ),
                icon: const Icon(Icons.replay),
                label: const Text('Tekrar dinle'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Mesafeler yaklaşıktır. GPS hatalı olabilir; bu uygulama beyaz '
              'baston veya refakatçinin yerine geçmez.',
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
