import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/announcer.dart';
import '../../core/services/service_providers.dart';
import '../../core/settings/app_settings.dart';
import '../../core/widgets/status_line.dart';
import '../../guidance/haptic_service.dart';
import '../../guidance/tts_service.dart';

/// Ayarlar ekranında her zaman görünen güvenlik uyarısı.
const safetyNotice =
    'Bu uygulama beyaz baston veya refakatçinin yerine '
    'geçmez; GPS hatalı olabilir.';

/// "Sesi dene" ile okunan örnek cümle.
const speechSample = 'Sesli yönlendirme örneği: on metre sonra sağa dönün.';

/// Bir ayar değişince okunan sesli onay ("Titreşim açıldı." gibi).
void _confirm(WidgetRef ref, String text) =>
    ref.read(announcerProvider).say(text);

String _onOff(bool value) => value ? 'açıldı' : 'kapatıldı';

/// Profil sekmesindeki satırların açtığı ayar bölümleri.
enum SettingsSection {
  accessibility('erisilebilirlik', 'Erişilebilirlik'),
  sound('ses', 'Ses'),
  vibration('titresim', 'Titreşim'),
  route('rota', 'Rota Tercihleri'),
  privacy('gizlilik', 'Gizlilik');

  final String slug;
  final String label;

  const SettingsSection(this.slug, this.label);

  static SettingsSection? fromSlug(String? slug) =>
      values.where((s) => s.slug == slug).firstOrNull;
}

/// Ayarlar. [section] verilirse yalnızca o bölüm gösterilir (Profil
/// sekmesinden), verilmezse tümü.
class SettingsScreen extends ConsumerWidget {
  final SettingsSection? section;

  const SettingsScreen({super.key, this.section});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final only = section;
    final children = only == null
        ? [
            const _SafetySection(),
            const _RouteSection(),
            const Divider(),
            const _AccessibilitySection(),
            const Divider(),
            const _SoundSection(),
            const Divider(),
            const _VibrationSection(),
            const Divider(),
            const _PrivacySection(),
            const Divider(),
            const _AccountSection(),
          ]
        : [
            switch (only) {
              SettingsSection.accessibility => const _AccessibilitySection(
                showHeader: false,
              ),
              SettingsSection.sound => const _SoundSection(showHeader: false),
              SettingsSection.vibration => const _VibrationSection(
                showHeader: false,
              ),
              SettingsSection.route => const _RouteSection(showHeader: false),
              SettingsSection.privacy => const _PrivacySection(
                showHeader: false,
              ),
            },
          ];
    return Scaffold(
      appBar: AppBar(title: Text(only?.label ?? 'Ayarlar')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
          children: children,
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String text;

  const _Header(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: SectionHeader(text),
  );
}

class _SafetySection extends StatelessWidget {
  const _SafetySection();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Header('Güvenlik'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: StatusLine(
                kind: StatusKind.warning,
                icon: Icons.health_and_safety_outlined,
                text: safetyNotice,
                style: theme.textTheme.titleMedium,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RouteSection extends ConsumerWidget {
  final bool showHeader;

  const _RouteSection({this.showHeader = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) const _Header('Rota'),
        SwitchListTile(
          value: settings.avoidStairs,
          onChanged: (value) async {
            await controller.setAvoidStairs(value);
            _confirm(ref, 'Merdivenden kaçınma ${_onOff(value)}.');
          },
          title: const Text('Merdivenden kesinlikle kaçın'),
          subtitle: Text(
            settings.avoidStairs
                ? 'Açık: merdivenli yollar rotalarda hiç kullanılmaz. Uygun '
                      'yol yoksa nedeni gösterilir.'
                : 'Kapalı: merdivenli yollar kullanılabilir; erişilebilir '
                      'rota yine de merdivenden kaçınmaya çalışır.',
          ),
        ),
        const Divider(),
        const _Header('Navigasyon'),
        SwitchListTile(
          value: settings.simulationMode,
          onChanged: (value) async {
            await controller.setSimulationMode(value);
            _confirm(ref, 'Simülasyon modu ${_onOff(value)}.');
          },
          title: const Text('Simülasyon modu'),
          subtitle: Text(
            settings.simulationMode
                ? 'Açık: sesli navigasyon GPS yerine sahte konumla çalışır; '
                      'ekranda simülasyon kontrolleri görünür.'
                : 'Kapalı: sesli navigasyon telefonun GPS konumunu kullanır.',
          ),
        ),
      ],
    );
  }
}

class _AccessibilitySection extends ConsumerWidget {
  final bool showHeader;

  const _AccessibilitySection({this.showHeader = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) const _Header('Görünüm'),
        SwitchListTile(
          value: settings.highContrast,
          onChanged: (value) async {
            await controller.setHighContrast(value);
            _confirm(ref, 'Yüksek kontrast ${_onOff(value)}.');
          },
          title: const Text('Yüksek kontrast'),
          subtitle: Text(
            settings.highContrast
                ? 'Açık: siyah-beyaz zemin ve kalın kenarlıklar kullanılıyor.'
                : 'Kapalı: standart renkler kullanılıyor.',
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Semantics(
            header: true,
            child: Text('Yazı boyutu', style: theme.textTheme.titleMedium),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Text(
            'Telefonunuzun yazı boyutu ayarının üzerine uygulanır.',
            style: theme.textTheme.bodyMedium,
          ),
        ),
        RadioGroup<double>(
          groupValue: settings.textScale,
          onChanged: (value) async {
            if (value == null) return;
            await controller.setTextScale(value);
            _confirm(ref, 'Yazı boyutu: ${textScaleOptions[value]}.');
          },
          child: Column(
            children: [
              for (final MapEntry(key: scale, value: label)
                  in textScaleOptions.entries)
                RadioListTile<double>(
                  value: scale,
                  title: Text('$label (%${(scale * 100).round()})'),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Örnek yazı: Kütüphane Girişi, 180 metre.',
                style: theme.textTheme.bodyLarge,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SoundSection extends ConsumerWidget {
  final bool showHeader;

  const _SoundSection({this.showHeader = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final tts = ref.watch(ttsServiceProvider);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) const _Header('Ses'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Semantics(
            header: true,
            child: Text('Konuşma hızı', style: theme.textTheme.titleMedium),
          ),
        ),
        RadioGroup<SpeechRate>(
          groupValue: settings.speechRate,
          onChanged: (value) async {
            if (value == null) return;
            await controller.setSpeechRate(value);
            _confirm(ref, 'Konuşma hızı: ${value.label}.');
          },
          child: Column(
            children: [
              for (final rate in SpeechRate.values)
                RadioListTile<SpeechRate>(value: rate, title: Text(rate.label)),
            ],
          ),
        ),
        if (tts.turkishVoiceAvailable == false)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: StatusLine(
              kind: StatusKind.warning,
              text:
                  'Telefonda Türkçe ses paketi bulunamadı. Telefon ayarlarından '
                  'metin okuma (TTS) için Türkçe sesi indirin.',
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: OutlinedButton.icon(
            onPressed: () => tts.speak(
              speechSample,
              priority: SpeechPriority.info,
              force: true,
            ),
            icon: const Icon(Icons.volume_up),
            label: const Text('Sesi dene'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
          ),
        ),
      ],
    );
  }
}

class _VibrationSection extends ConsumerWidget {
  final bool showHeader;

  const _VibrationSection({this.showHeader = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) const _Header('Titreşim'),
        SwitchListTile(
          value: settings.vibrationEnabled,
          onChanged: (value) async {
            await controller.setVibrationEnabled(value);
            _confirm(ref, 'Titreşim ${_onOff(value)}.');
          },
          title: const Text('Titreşimli uyarılar'),
          subtitle: Text(
            settings.vibrationEnabled
                ? 'Açık: dönüşte iki kısa, rotadan sapınca bir uzun, varışta '
                      'iki uzun titreşim.'
                : 'Kapalı: yalnızca sesli uyarılar.',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: OutlinedButton.icon(
            onPressed: settings.vibrationEnabled
                ? () => ref.read(hapticServiceProvider).play(HapticPattern.turn)
                : null,
            icon: const Icon(Icons.vibration),
            label: const Text('Titreşimi dene'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
          ),
        ),
      ],
    );
  }
}

/// Uygulamanın hangi veriyi ne zaman gönderdiğinin özeti.
class _PrivacySection extends ConsumerWidget {
  final bool showHeader;

  const _PrivacySection({this.showHeader = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final demo = ref.watch(backendModeProvider).isDemo;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showHeader) const SectionHeader('Gizlilik'),
          const StatusLine(
            kind: StatusKind.info,
            icon: Icons.lock_outline,
            text: privacyLocationText,
          ),
          const StatusLine(
            kind: StatusKind.info,
            icon: Icons.flag_outlined,
            text:
                'Engel bildirimi: göndermeden önce hangi bilgilerin gideceği '
                'gösterilir. Adınız, telefon numaranız veya e-postanız '
                'gönderilmez.',
          ),
          const StatusLine(
            kind: StatusKind.info,
            icon: Icons.my_location,
            text:
                'Navigasyon ve "Neredeyim?": konumunuz yalnızca telefonda '
                'kullanılır, hiçbir yere gönderilmez.',
          ),
          StatusLine(
            kind: StatusKind.info,
            icon: demo ? Icons.science_outlined : Icons.cloud_outlined,
            text: demo
                ? 'Demo modu: hiçbir veri telefondan çıkmaz.'
                : 'Bildirimler ve yardım talepleri kampüs sunucusunda '
                      '(Firebase) tutulur.',
          ),
        ],
      ),
    );
  }
}

/// Yardım talebindeki konum paylaşımının kısa açıklaması (Gizlilik bölümü
/// ve Gönüllü Desteği sekmesindeki kilit notu).
const privacyLocationText =
    'Yardım talebi: gönüllüler yalnızca yaklaşık bölgenizi (yaklaşık 200 '
    'metre) görür. Kesin konumunuz yalnızca sizin onayınızla ve yalnızca '
    'talebi kabul eden gönüllüyle, yardım süresince paylaşılır. Yardım '
    'bitince ya da iptal edilince paylaşım durur ve konum kaydı silinir.';

class _AccountSection extends ConsumerWidget {
  const _AccountSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final demo = ref.watch(backendModeProvider).isDemo;
    final user = ref.watch(currentUserProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Header('Hesap ve veri'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: StatusLine(
            kind: StatusKind.info,
            icon: demo ? Icons.science_outlined : Icons.cloud_outlined,
            text: demo
                ? 'Demo modu: Firebase yapılandırılmamış. Engel bildirimi '
                      've yardım talepleri yalnızca bu telefonda tutulur; '
                      'kimseye gönderilmez.'
                : 'Firebase bağlı. Engel bildirimleri ve yardım talepleri '
                      'kampüs sunucusuna gönderilir.',
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: StatusLine(
            kind: StatusKind.info,
            icon: Icons.person_outline,
            text: user == null
                ? 'Oturum: açılmadı.'
                : 'Oturum: ${user.role.label}'
                      '${user.isAnonymous ? ' (üyeliksiz)' : ''}.',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: OutlinedButton(
            onPressed: () => context.push(AppRoutes.signIn),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(
              demo
                  ? 'Demo rolü seç (gönüllü / yönetici)'
                  : 'Gönüllü / yönetici girişi',
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: OutlinedButton(
            onPressed: () => context.push(AppRoutes.about),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Hakkında ve lisanslar'),
          ),
        ),
        if (demo)
          SwitchListTile(
            value: ref.watch(demoOfflineProvider),
            onChanged: ref.read(demoOfflineProvider.notifier).set,
            title: const Text('Demo: internet yokmuş gibi davran'),
            subtitle: const Text(
              'Açıkken engel bildirimleri gönderilemez ve telefondaki '
              'kuyrukta bekler.',
            ),
          ),
      ],
    );
  }
}
