import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/campus_graph_provider.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/announcer.dart';
import '../../core/services/service_providers.dart';
import '../../core/services/speech_recognizer.dart';
import '../../core/text/turkish_text.dart';
import '../../core/widgets/simple_page.dart';
import '../../guidance/haptic_service.dart';
import '../../models/campus_node.dart';
import '../destination/voice_match.dart';
import '../home/home_providers.dart';

const voicePrompt = 'Gitmek istediğiniz yeri söyleyin';

enum _Phase { prompting, listening, choices }

/// "Nereye gitmek istiyorsun?": ekran açılınca "Gitmek istediğiniz yeri
/// söyleyin" denir ve mikrofon açılır.
/// - Tek yer bulunursa rota özetine geçilir.
/// - Birden çok yer uyarsa en fazla 3 seçenek büyük düğme olur.
/// - Mikrofon izni yoksa, kullanıcı konuşmazsa ya da yer bulunamazsa hedef
///   listesi açılır.
class VoiceDestinationScreen extends ConsumerStatefulWidget {
  const VoiceDestinationScreen({super.key});

  @override
  ConsumerState<VoiceDestinationScreen> createState() =>
      _VoiceDestinationScreenState();
}

class _VoiceDestinationScreenState
    extends ConsumerState<VoiceDestinationScreen> {
  _Phase _phase = _Phase.prompting;
  List<CampusNode> _choices = const [];
  bool _leaving = false;
  late final SpeechRecognizer _recognizer;

  @override
  void initState() {
    super.initState();
    _recognizer = ref.read(speechRecognizerProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _leaving = true;
    _recognizer.cancel();
    super.dispose();
  }

  Future<void> _run() async {
    final announcer = ref.read(announcerProvider);
    await announcer.sayPagePurposeAndWait(voicePrompt);
    if (!mounted || _leaving) return;
    setState(() => _phase = _Phase.listening);
    // Mikrofonun açıldığını görmeyen kullanıcı için kısa titreşim.
    ref.read(hapticServiceProvider).play(HapticPattern.general);
    final result = await _recognizer.listenOnce();
    if (!mounted || _leaving) return;

    switch (result) {
      case RecognizerUnavailable():
        _toList('Mikrofon kullanılamıyor. Hedef listesini açıyorum.');
      case NothingHeard():
        _toList('Sizi duyamadım. Hedef listesini açıyorum.');
      case Heard(:final text):
        final graph = ref.read(campusGraphProvider).requireValue;
        final matches = matchDestinations(
          graph,
          text,
          visits: ref.read(targetVisitsProvider),
        );
        if (matches.isEmpty) {
          _toList(
            '"$text" için kayıtlı bir yer bulamadım. Hedef listesini '
            'açıyorum.',
          );
        } else if (matches.length == 1) {
          _leaving = true;
          context.pushReplacement(AppRoutes.routeFoundFor(matches.single.id));
        } else {
          setState(() {
            _phase = _Phase.choices;
            _choices = matches;
          });
          announcer.say(
            '${matches.length} yer bulundu: '
            '${joinTurkish([for (final m in matches) m.name])}. '
            'Gitmek istediğinizi seçin.',
          );
        }
    }
  }

  void _toList([String? message]) {
    if (_leaving) return;
    _leaving = true;
    _recognizer.cancel();
    if (message != null) ref.read(announcerProvider).say(message);
    context.pushReplacement(AppRoutes.pickTarget);
  }

  @override
  Widget build(BuildContext context) {
    final listButton = BigButton(
      label: 'Listeden Seç',
      icon: Icons.list,
      semanticsLabel:
          'Listeden seç. Konuşmadan, hedef listesinden seçmek için çift '
          'dokunun.',
      onPressed: _toList,
    );
    if (_phase == _Phase.choices) {
      return SimplePage(
        title: 'Hangisine gitmek istiyorsunuz?',
        children: [
          Expanded(
            child: BigButtonColumn(
              fill: true,
              buttons: [
                for (final node in _choices)
                  BigButton(
                    label: node.name,
                    icon: Icons.location_on,
                    tone: BigButtonTone.hero,
                    semanticsLabel:
                        '${node.name}. Bu yere rota için çift dokunun.',
                    onPressed: () {
                      _leaving = true;
                      context.pushReplacement(AppRoutes.routeFoundFor(node.id));
                    },
                  ),
                listButton,
              ],
            ),
          ),
        ],
      );
    }
    final listening = _phase == _Phase.listening;
    final theme = Theme.of(context);
    return SimplePage(
      title: voicePrompt,
      children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                listening ? Icons.mic : Icons.mic_none,
                size: 96,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                listening ? 'Dinliyorum…' : 'Mikrofon açılıyor…',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        listButton,
      ],
    );
  }
}
