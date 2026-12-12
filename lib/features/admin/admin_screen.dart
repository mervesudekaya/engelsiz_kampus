import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/admin/demo_samples.dart';
import '../../backend/auth/access_policy.dart';
import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/models/app_user.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/simple_page.dart' show isLargeText;
import '../../core/widgets/status_line.dart';
import '../account/access_denied_view.dart';
import 'admin_common.dart';
import 'admin_reports_tab.dart';
import 'admin_requests_tab.dart';
import 'admin_volunteers_tab.dart';

export 'admin_common.dart' show formatDateTime;

/// Engelli Öğrenci Birimi personeli için yönetici paneli: Özet, Talepler,
/// Bildirimler, Gönüllüler. Yalnızca @kastamonu.edu.tr + doğrulanmış mail +
/// Firestore'da yönetici rolü (aynı koşul firestore.rules'ta da var).
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    final denial = adminAccess(user);
    final design = AppDesign.of(context);
    final allowed = denial == null && user != null;
    final bar = AppBar(
      title: const Text('Yönetici paneli'),
      // Yönetici tarafının vurgusu: koyu lacivert üst çubuk.
      backgroundColor: design.staffAccent,
      foregroundColor: design.onStaffAccent,
      titleTextStyle: Theme.of(context).appBarTheme.titleTextStyle
          ?.copyWith(color: design.onStaffAccent),
      bottom: allowed
          ? _ClampedTabBar(
              tabBar: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: design.onStaffAccent,
                unselectedLabelColor: design.onStaffAccent.withValues(
                  alpha: 0.8,
                ),
                indicatorColor: design.onStaffAccent,
                indicatorWeight: 4,
                labelStyle: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
                tabs: const [
                  Tab(text: 'Özet'),
                  Tab(text: 'Talepler'),
                  Tab(text: 'Bildirimler'),
                  Tab(text: 'Gönüllüler'),
                ],
              ),
            )
          : null,
    );
    final body = SafeArea(
      top: false,
      child: allowed
          ? _AdminPanel(user: user)
          : AccessDeniedView(
              panel: Panel.admin,
              denial: denial ?? AccessDenial.notSignedIn,
            ),
    );
    final scaffold = Scaffold(appBar: bar, body: body);
    return allowed
        ? DefaultTabController(length: 4, child: scaffold)
        : scaffold;
  }
}

class _AdminPanel extends ConsumerStatefulWidget {
  final AppUser user;

  const _AdminPanel({required this.user});

  @override
  ConsumerState<_AdminPanel> createState() => _AdminPanelState();
}

class _AdminPanelState extends ConsumerState<_AdminPanel> {
  @override
  void initState() {
    super.initState();
    // Demo: panel boş görünmesin; örnek talepler, bildirimler.
    if (ref.read(backendModeProvider).isDemo &&
        ref.read(demoAdminSamplesProvider)) {
      seedDemoSamples(ref.read(localBackendProvider));
    }
  }

  @override
  Widget build(BuildContext context) {
    final demo = ref.watch(backendModeProvider).isDemo;
    final user = widget.user;
    return TabBarView(
      children: [
        _SummaryTab(demo: demo),
        AdminRequestsTab(staff: user, demo: demo),
        AdminReportsTab(staff: user, demo: demo),
        AdminVolunteersTab(staff: user, demo: demo),
      ],
    );
  }
}

/// Sekme başlıkları büyük yazıda üst çubuğun yüksekliğini aşmasın diye
/// en çok 1,4 kat büyür (içerik tam büyüklükte kalır).
class _ClampedTabBar extends StatelessWidget implements PreferredSizeWidget {
  final TabBar tabBar;

  const _ClampedTabBar({required this.tabBar});

  @override
  Size get preferredSize => tabBar.preferredSize;

  @override
  Widget build(BuildContext context) =>
      MediaQuery.withClampedTextScaling(maxScaleFactor: 1.4, child: tabBar);
}

/// Demo modunda her sekmenin başında. Büyük yazıda kısa metin.
class DemoNotice extends StatelessWidget {
  const DemoNotice({super.key});

  @override
  Widget build(BuildContext context) => StatusLine(
    kind: StatusKind.info,
    icon: Icons.science_outlined,
    text: isLargeText(context)
        ? 'Demo: örnek veriler, gerçek değil.'
        : 'Demo: örnek verilerle çalışır. Talepler, bildirimler ve '
              'gönüllüler gerçek değildir; kimseye bildirim gitmez.',
  );
}

class _SummaryTab extends ConsumerWidget {
  final bool demo;

  const _SummaryTab({required this.demo});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(staffRequestsProvider).value;
    final pending = ref.watch(pendingReportsProvider).value;
    final obstacles = ref.watch(activeObstaclesProvider).value;
    final volunteers = ref.watch(volunteersProvider).value;
    final now = DateTime.now();

    final unanswered = requests == null
        ? null
        : StaffRequestGroups.of(requests).unanswered.length;
    final closed = obstacles?.where((o) => o.isActiveAt(now)).length;
    // Aktif: pasif değil ve maili doğrulanmış (panele girebilir).
    final active = volunteers
        ?.where((v) => !v.suspended && v.emailVerified)
        .length;
    final available = volunteers
        ?.where((v) => !v.suspended && v.emailVerified && v.isAvailable)
        .length;

    void open(int tab) => DefaultTabController.of(context).animateTo(tab);

    final cards = [
      _SummaryCard(
        title: 'Cevapsız yardım talepleri',
        value: unanswered,
        urgent: (unanswered ?? 0) > 0,
        icon: Icons.sos_outlined,
        detail: switch (unanswered) {
          null => 'Yükleniyor…',
          0 => 'Birime düşen talep yok.',
          final n =>
            'Acil: $n talep birime düştü, hiçbir gönüllü kabul etmedi.',
        },
        action: 'Talepleri aç',
        onTap: () => open(1),
      ),
      _SummaryCard(
        title: 'Bekleyen engel bildirimleri',
        value: pending?.length,
        icon: Icons.report_outlined,
        detail: switch (pending?.length) {
          null => 'Yükleniyor…',
          0 => 'Onay bekleyen bildirim yok.',
          final n => '$n bildirim onay ya da ret bekliyor.',
        },
        action: 'Bildirimleri aç',
        onTap: () => open(2),
      ),
      _SummaryCard(
        title: 'Müsait gönüllü',
        value: available,
        icon: Icons.volunteer_activism_outlined,
        detail: active == null
            ? 'Yükleniyor…'
            : 'Aktif gönüllü: $active. Şu an müsait: ${available ?? 0}.',
        action: 'Gönüllüleri aç',
        onTap: () => open(3),
      ),
      _SummaryCard(
        title: 'Kapalı güzergâhlar',
        value: closed,
        icon: Icons.block_outlined,
        detail: switch (closed) {
          null => 'Yükleniyor…',
          0 => 'Onaylı engelle kapatılmış yol yok.',
          final n => '$n yol parçası rotalarda kullanılmıyor.',
        },
        action: 'Bildirimleri aç',
        onTap: () => open(2),
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (demo) const DemoNotice(),
        const SectionHeader('Özet'),
        ...cards,
      ],
    );
  }
}

/// Özet kartı: büyük sayı, başlık, tek cümle açıklama. Dokununca ilgili
/// sekme açılır. Acil durum yalnızca renkle değil, "Acil" yazısı ve ikonla
/// da belirtilir.
class _SummaryCard extends StatelessWidget {
  final String title;
  final int? value;
  final String detail;
  final IconData icon;
  final String action;
  final VoidCallback onTap;
  final bool urgent;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.detail,
    required this.icon,
    required this.action,
    required this.onTap,
    this.urgent = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = urgent ? scheme.errorContainer : null;
    final foreground = urgent ? scheme.onErrorContainer : scheme.onSurface;
    return Semantics(
      button: true,
      label:
          '$title: ${value ?? 'yükleniyor'}. ${urgent ? 'Acil. ' : ''}'
          '$detail $action.',
      excludeSemantics: true,
      child: Card(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: urgent
              ? BorderSide(color: scheme.error, width: 3)
              : BorderSide(color: scheme.outlineVariant),
        ),
        margin: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Büyük yazıda alt satıra geçebilsin.
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      urgent ? Icons.warning_amber_rounded : icon,
                      color: urgent ? scheme.error : scheme.primary,
                      size: 32,
                    ),
                    Text(
                      value?.toString() ?? '–',
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: foreground,
                      ),
                    ),
                    if (urgent)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.error,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'ACİL',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: scheme.onError,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: foreground,
                  ),
                ),
                Text(
                  detail,
                  style: theme.textTheme.bodyLarge?.copyWith(color: foreground),
                ),
                const SizedBox(height: 4),
                Text(
                  '$action ›',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: urgent ? scheme.error : scheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
