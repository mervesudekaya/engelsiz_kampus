import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/auth/auth_service.dart';
import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/help/help_escalation.dart';
import '../../backend/help/help_session.dart';
import '../../backend/models/app_user.dart';
import '../../backend/models/help_request.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/announcer.dart';
import '../../core/widgets/simple_page.dart';
import 'safety_call_button.dart';

/// 2. adımdaki onay sorusu.
const helpConsentQuestion =
    'Konumun yalnızca sana yardım edecek gönüllüyle paylaşılacak. '
    'Onaylıyor musun?';

IconData helpTypeIcon(HelpType type) => switch (type) {
  HelpType.lost => Icons.explore_off,
  HelpType.obstacle => Icons.report_problem_outlined,
  HelpType.findEntrance => Icons.door_front_door_outlined,
  HelpType.guidance => Icons.accessibility_new,
  HelpType.other => Icons.help_outline,
};

/// Gönüllüden yardım isteme, üç adım:
/// 1. "Ne tür yardım istiyorsunuz?" (dört büyük düğme)
/// 2. Konum onayı: "Evet, yardım iste" / "Vazgeç"
/// 3. Durum: sesli okunur, her değişiklikte sesli bildirilir; en altta
///    "Talebi İptal Et".
/// Etkin bir talep varsa doğrudan 3. adım açılır. Her adımda altta büyük
/// "Güvenliği Ara" düğmesi durur.
class HelpRequestScreen extends ConsumerStatefulWidget {
  const HelpRequestScreen({super.key});

  @override
  ConsumerState<HelpRequestScreen> createState() => _HelpRequestScreenState();
}

class _HelpRequestScreenState extends ConsumerState<HelpRequestScreen> {
  HelpType? _type;
  bool _sending = false;
  String? _error;

  void _leave() =>
      context.canPop() ? context.pop() : context.go(AppRoutes.home);

  Future<void> _send() async {
    final type = _type;
    if (type == null) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(helpSessionProvider.notifier).start(type);
    } catch (e) {
      if (!mounted) return;
      final message = 'Talep gönderilemedi. $e';
      setState(() => _error = message);
      ref.read(announcerProvider).say(message);
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(helpSessionProvider);
    final request = session.request;
    if (request != null) {
      return _StatusStep(session: session, onLeave: _leave);
    }
    final type = _type;
    if (type == null) return _typeStep();
    return _consentStep(type);
  }

  Widget _typeStep() => SimplePage(
    title: 'Ne tür yardım istiyorsun?',
    pinned: const SafetyCallButton(),
    children: [
      Expanded(
        child: BigButtonColumn(
          fill: true,
          buttons: [
            for (final type in HelpType.studentChoices)
              BigButton(
                label: type.label,
                icon: helpTypeIcon(type),
                onPressed: () => setState(() => _type = type),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _consentStep(HelpType type) {
    final demo = ref.watch(backendModeProvider).isDemo;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _type = null);
      },
      child: SimplePage(
        title: helpConsentQuestion,
        onBack: () => setState(() => _type = null),
        pinned: const SafetyCallButton(),
        subtitle: Text(
          [
            'Yardım türü: ${type.label}.',
            if (demo) 'Demo: talep simüle edilir, kimseye gitmez.',
            ?_error,
          ].join(' '),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        children: [
          Expanded(
            child: BigButtonColumn(
              fill: true,
              buttons: [
                BigButton(
                  label: _sending ? 'Gönderiliyor…' : 'Evet, yardım iste',
                  icon: Icons.check,
                  tone: BigButtonTone.hero,
                  onPressed: _sending ? null : _send,
                ),
                BigButton(
                  label: 'Vazgeç',
                  icon: Icons.close,
                  onPressed: _sending ? null : _leave,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 3. adım: talebin durumu. Durum değişince [HelpSession] sesli bildirir;
/// bu yüzden metin ayrıca canlı bölge (liveRegion) yapılmaz, iki kez
/// okunmasın.
class _StatusStep extends ConsumerWidget {
  final HelpSessionState session;
  final VoidCallback onLeave;

  const _StatusStep({required this.session, required this.onLeave});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final request = session.request!;
    final status = request.status;
    final controller = ref.read(helpSessionProvider.notifier);
    final demo = ref.watch(backendModeProvider).isDemo;
    final note = session.note;
    final demoVolunteer = demo ? _demoVolunteerFor(request, ref) : null;

    final buttons = <Widget>[
      if (status == HelpStatus.accepted)
        BigButton(
          label: 'Yardım Tamamlandı',
          icon: Icons.check,
          tone: BigButtonTone.hero,
          onPressed: controller.complete,
        ),
      if (demo && status == HelpStatus.open && demoVolunteer != null) ...[
        BigButton(
          label: 'Demo: bir gönüllü kabul etsin',
          icon: Icons.science_outlined,
          semanticsLabel:
              'Demo: bir gönüllü kabul etsin. Gerçek bir gönüllüye gitmez.',
          onPressed: () => ref
              .read(helpServiceProvider)
              .accept(
                request.id,
                demoVolunteer,
                volunteerName: demoVolunteerName,
                etaMinutes: demoVolunteerEtaMinutes,
              ),
        ),
        BigButton(
          label: 'Demo: gönüllü "müsait değilim" desin',
          icon: Icons.science_outlined,
          semanticsLabel:
              'Demo: bir gönüllü müsait değilim desin. Talep sıradakine '
              'geçer.',
          onPressed: () =>
              ref.read(helpServiceProvider).decline(request.id, demoVolunteer),
        ),
      ],
      if (demo &&
          status == HelpStatus.accepted &&
          request.acceptedBy != null) ...[
        if (request.departedAt == null)
          BigButton(
            label: 'Demo: gönüllü yola çıksın',
            icon: Icons.science_outlined,
            onPressed: () => ref
                .read(helpServiceProvider)
                .markDeparted(request.id, request.acceptedBy!),
          )
        else if (request.arrivedAt == null)
          BigButton(
            label: 'Demo: gönüllü yanına varsın',
            icon: Icons.science_outlined,
            onPressed: () => ref
                .read(helpServiceProvider)
                .markArrived(request.id, request.acceptedBy!),
          ),
        BigButton(
          label: 'Demo: gönüllü talebi bıraksın',
          icon: Icons.science_outlined,
          semanticsLabel:
              'Demo: gönüllü talebi bıraksın. Talep yeniden sıraya döner.',
          onPressed: () => ref
              .read(helpServiceProvider)
              .release(request.id, request.acceptedBy!),
        ),
      ],
      if (status == HelpStatus.expired)
        BigButton(
          label: 'Yeniden Dene',
          icon: Icons.refresh,
          tone: BigButtonTone.hero,
          onPressed: controller.clear,
        ),
      if (status.isFinished)
        BigButton(
          label: 'Ana Ekrana Dön',
          icon: Icons.home_outlined,
          onPressed: () {
            controller.clear();
            context.go(AppRoutes.home);
          },
        )
      else
        BigButton(
          label: 'Talebi İptal Et',
          icon: Icons.close,
          tone: BigButtonTone.danger,
          onPressed: controller.cancel,
        ),
    ];

    return SimplePage(
      title: helpStatusSentence(request, demo: demo),
      onBack: onLeave,
      pinned: const SafetyCallButton(),
      subtitle: Text(
        [
          'Yardım türü: ${request.type.label}.',
          if (status == HelpStatus.open)
            helpStageLine(request.stage, demo: demo),
          ?note,
        ].join(' '),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      children: [
        const Spacer(),
        BigButtonColumn(buttons: buttons),
      ],
    );
  }

  static String? _demoVolunteerFor(HelpRequest request, WidgetRef ref) =>
      demoVolunteerFor(
        request,
        demoVolunteerUid: DemoAuthService.demoUids[UserRole.volunteer]!,
        simulated: ref.read(demoSimulatedVolunteersProvider),
      );
}
