import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_mode.dart';
import '../../core/data/campus_graph_provider.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/announcer.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/simple_page.dart';
import '../home/home_providers.dart';

/// Ekran okuyucunun ana ekranda okuduğu düğme etiketleri.
abstract final class StudentHomeLabels {
  static const where = 'Nereye gitmek istiyorsun? Gideceğin yeri sesle söyle.';
  static const pickFromList =
      'Listeden Hedef Seç. Konuşmadan, hedef listesinden seç.';
  static const whereAmI = 'Neredeyim? Konumunu sesli duy.';
  static const help = 'Yardım İste. Gönüllüden yardım iste.';
  static const report = 'Engel Bildir. Yoldaki bir engeli bildir.';
  static const settings = 'Ayarlar';
}

/// Üstteki tek satırlık durum, ör. "Engelsiz Kampüs · GPS açık · Demo".
String studentStatusLine({required bool? gpsOn, required bool demo}) => [
  'Engelsiz Kampüs',
  switch (gpsOn) {
    null => 'GPS denetleniyor',
    true => 'GPS açık',
    false => 'GPS kapalı',
  },
  if (demo) 'Demo',
].join(' · ');

/// Öğrenci ana ekranı: üstte tek satır durum, ekranın geri kalanını eşit
/// paylaşan beş büyük gradyan düğme (en fazla 5 ana öğe) ve sağ üstte
/// küçük "Ayarlar". "Listeden Hedef Seç" mikrofon izni vermeyen ya da
/// kalabalıkta konuşmak istemeyen öğrenci içindir. Ekran okuyucu
/// sırası: durum, dört düğme, Ayarlar.
class StudentHomeScreen extends ConsumerStatefulWidget {
  const StudentHomeScreen({super.key});

  @override
  ConsumerState<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends ConsumerState<StudentHomeScreen> {
  /// "Neredeyim?" sonucunun kısa hali (düğmenin altında).
  String? _whereAmIResult;
  bool _locating = false;

  Future<void> _whereAmI() async {
    final announcer = ref.read(announcerProvider);
    setState(() => _locating = true);
    HomeLocation? location;
    try {
      location = await ref.read(homeLocationProvider.notifier).refresh();
    } catch (_) {
      location = null;
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      _whereAmIResult = location?.shortText ?? 'Konum alınamadı';
    });
    announcer.say(location?.spokenText ?? 'Konum alınamadı.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final location = ref.watch(homeLocationProvider);
    final demo =
        ref.watch(backendModeProvider).isDemo ||
        ref.watch(campusGraphIsDemoProvider);
    final status = studentStatusLine(
      gpsOn: location.value?.gpsActive,
      demo: demo,
    );
    final detail = _locating ? 'Konum alınıyor…' : _whereAmIResult;
    // Büyük yazıda düğmeler ekrana sığmaz; "Yardım İste" kaydırmadan
    // ulaşılabilsin diye ekranın altına sabitlenir.
    final large = isLargeText(context);
    final help = BigButton(
      label: 'Yardım İste',
      icon: Icons.support_agent,
      tone: BigButtonTone.hero,
      semanticsLabel: StudentHomeLabels.help,
      onPressed: () => context.push(AppRoutes.help),
    );

    final header = Row(
      children: [
        Expanded(
          child: Semantics(
            sortKey: const OrdinalSortKey(0),
            container: true,
            header: true,
            liveRegion: true,
            child: clampLargeText(
              child: Text(
                status,
                // Büyük yazıda üst satır sabit durduğu için en fazla iki
                // satır görünür; ekran okuyucu yine metnin tamamını okur.
                maxLines: large ? 2 : null,
                overflow: large ? TextOverflow.ellipsis : null,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpace.s1),
        Semantics(
          sortKey: const OrdinalSortKey(2),
          container: true,
          child: _SettingsButton(
            onPressed: () => context.push(AppRoutes.studentSettings),
          ),
        ),
      ],
    );
    final buttons = <Widget>[
      BigButton(
        label: 'Nereye gitmek istiyorsun?',
        icon: Icons.location_on,
        tone: BigButtonTone.hero,
        semanticsLabel: StudentHomeLabels.where,
        onPressed: () => context.push(AppRoutes.voiceDestination),
      ),
      BigButton(
        label: 'Listeden Hedef Seç',
        icon: Icons.list_alt,
        tone: BigButtonTone.hero,
        semanticsLabel: StudentHomeLabels.pickFromList,
        onPressed: () => context.push(AppRoutes.pickTarget),
      ),
      BigButton(
        label: 'Neredeyim?',
        icon: Icons.my_location,
        tone: BigButtonTone.hero,
        detail: detail,
        semanticsLabel: detail == null
            ? StudentHomeLabels.whereAmI
            : 'Neredeyim? Son sonuç: $detail. Yeniden '
                  'sesli duymak için seç.',
        onPressed: _locating ? null : _whereAmI,
      ),
      if (!large) help,
      BigButton(
        label: 'Engel Bildir',
        icon: Icons.report_problem_outlined,
        tone: BigButtonTone.hero,
        semanticsLabel: StudentHomeLabels.report,
        onPressed: () => context.push(AppRoutes.quickReport),
      ),
    ];
    Widget column(bool fill) => Semantics(
      sortKey: const OrdinalSortKey(1),
      container: true,
      explicitChildNodes: true,
      child: BigButtonColumn(fill: fill, buttons: buttons),
    );

    // Düğmeler ekranın geri kalanını eşit paylaşır; sığmazlarsa (kısa
    // ekran, büyük yazı) ekran kaydırılır.
    // Büyük yazıda üst satır (durum + Ayarlar) kaydırma alanının dışında,
    // üstte sabit kalır: böylece ekran okuyucu Ayarlar'ı alttaki sabit
    // Yardım İste'den de sonra, en son okur.
    final scroll = LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.s2),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - 2 * AppSpace.s2).clamp(
              0,
              double.infinity,
            ),
          ),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!large) ...[header, const SizedBox(height: AppSpace.s2)],
                Expanded(child: column(true)),
              ],
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.s2,
                      AppSpace.s1,
                      AppSpace.s2,
                      0,
                    ),
                    child: header,
                  ),
                  Expanded(
                    child: Semantics(
                      sortKey: const OrdinalSortKey(1),
                      child: scroll,
                    ),
                  ),
                  Semantics(
                    sortKey: const OrdinalSortKey(1.5),
                    container: true,
                    child: PinnedBottom(child: help),
                  ),
                ],
              )
            : scroll,
      ),
    );
  }
}

/// Sağ üstteki küçük görünümlü ama 64 x 64 dp dokunma alanlı düğme.
class _SettingsButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _SettingsButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: StudentHomeLabels.settings,
      onTap: onPressed,
      excludeSemantics: true,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(simpleMinTarget, simpleMinTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s1),
          foregroundColor: theme.colorScheme.onSurface,
        ),
        child: clampLargeText(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.settings_outlined, size: 28),
              Text(
                'Ayarlar',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
