import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/models/app_user.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/tab_widgets.dart';
import '../settings/settings_screen.dart';

/// Profil sekmesinde rolün adı: standart (anonim) kullanıcı "Misafir"dir.
String profileRoleLabel(UserRole role) => switch (role) {
  UserRole.user => 'Misafir',
  UserRole.volunteer => 'Gönüllü',
  UserRole.admin => 'Yönetici',
};

/// Profil sekmesi (gönüllü ve yönetici): rol, ayarlar, hakkında; gönüllü /
/// yönetici araçları.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(currentUserProvider).value?.role ?? UserRole.user;
    final demo = ref.watch(backendModeProvider).isDemo;

    Widget settingsTile(SettingsSection section, IconData icon, String sub) =>
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.s1),
          child: ActionTile(
            icon: icon,
            title: section.label,
            subtitle: sub,
            onTap: () => context.push(AppRoutes.settingsSection(section.slug)),
          ),
        );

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
            const TabPageTitle('Profil'),
            const SizedBox(height: AppSpace.s2),
            _RoleCard(role: role, demo: demo),
            const SizedBox(height: AppSpace.s3),
            // Profil sekmesini yalnızca gönüllü ve yönetici görür; öğrenci
            // girişi Ayarlar > Diğer Ayarlar'dadır.
            if (role.canVolunteer) ...[
              const SectionTitle('Gönüllülük'),
              const SizedBox(height: AppSpace.s1),
              ActionTile(
                icon: Icons.volunteer_activism,
                title: 'Gönüllü paneli',
                subtitle: 'Müsaitlik durumunuz ve gelen yardım talepleri',
                onTap: () => context.push(AppRoutes.volunteer),
              ),
              const SizedBox(height: AppSpace.s3),
            ],
            const SectionTitle('Ayarlar'),
            const SizedBox(height: AppSpace.s1),
            settingsTile(
              SettingsSection.accessibility,
              Icons.accessibility_new,
              'Yüksek kontrast, yazı boyutu',
            ),
            settingsTile(
              SettingsSection.sound,
              Icons.volume_up_outlined,
              'Konuşma hızı, sesi dene',
            ),
            settingsTile(
              SettingsSection.vibration,
              Icons.vibration,
              'Titreşimli uyarılar',
            ),
            settingsTile(
              SettingsSection.route,
              Icons.alt_route,
              'Merdivenden kaçınma, simülasyon',
            ),
            settingsTile(
              SettingsSection.privacy,
              Icons.lock_outline,
              'Hangi veri ne zaman paylaşılır',
            ),
            ActionTile(
              icon: Icons.info_outline,
              title: 'Hakkında',
              subtitle: 'Algoritma, veri kaynakları, sınırlılıklar',
              semanticsLabel:
                  'Uygulama hakkında. Algoritma, veri kaynakları ve bilinen '
                  'sınırlılıklar.',
              onTap: () => context.push(AppRoutes.about),
            ),
            const SizedBox(height: AppSpace.s1),
            ActionTile(
              icon: Icons.settings_outlined,
              title: 'Tüm ayarlar',
              subtitle: 'Güvenlik uyarısı, hesap ve veri dahil',
              onTap: () => context.push(AppRoutes.settings),
            ),
            if (role.isAdmin) ...[
              const SizedBox(height: AppSpace.s3),
              const SectionTitle('Yönetim ve Araştırma'),
              const SizedBox(height: AppSpace.s1),
              ActionTile(
                icon: Icons.admin_panel_settings_outlined,
                title: 'Yönetici paneli',
                subtitle: 'Bekleyen engel bildirimlerini onaylayın',
                onTap: () => context.push(AppRoutes.admin),
              ),
              const SizedBox(height: AppSpace.s1),
              ActionTile(
                icon: Icons.analytics_outlined,
                title: 'Rota Analizi',
                subtitle:
                    'İki algoritmayı birçok nokta çifti için karşılaştırın',
                semanticsLabel:
                    'Rota analizi. En kısa ve erişilebilir algoritmayı birçok '
                    'nokta çifti için karşılaştırın.',
                onTap: () => context.push(AppRoutes.analytics),
              ),
            ],
            if (role != UserRole.user) ...[
              const SizedBox(height: AppSpace.s3),
              OutlinedButton.icon(
                onPressed: () => ref.read(authServiceProvider).signOut(),
                icon: const Icon(Icons.logout),
                label: const Text('Çıkış yap'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  final UserRole role;
  final bool demo;

  const _RoleCard({required this.role, required this.demo});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = profileRoleLabel(role);
    return Semantics(
      container: true,
      label: 'Rolünüz: $label${demo ? ' (demo)' : ''}',
      excludeSemantics: true,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s2),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: scheme.primaryContainer,
                child: Icon(
                  switch (role) {
                    UserRole.user => Icons.person_outline,
                    UserRole.volunteer => Icons.volunteer_activism,
                    UserRole.admin => Icons.admin_panel_settings,
                  },
                  size: 30,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: AppSpace.s2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rolünüz',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      label,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (role == UserRole.user)
                      Text(
                        'Üye olmadan kullanıyorsunuz.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    if (demo) ...[
                      const SizedBox(height: AppSpace.s1),
                      const StatusBadge(
                        icon: Icons.science_outlined,
                        text: 'Demo',
                        semanticsLabel: 'Demo modu',
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
