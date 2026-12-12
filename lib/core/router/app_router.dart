import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/auth/access_policy.dart';
import '../../backend/backend_providers.dart';
import '../../backend/models/app_user.dart';
import '../../features/about/about_screen.dart';
import '../../features/account/sign_in_screen.dart';
import '../../features/account/student_sign_in_screen.dart';
import '../../features/admin/admin_screen.dart';
import '../../features/analytics/analytics_screen.dart';
import '../../features/destination/location_picker_screen.dart';
import '../../features/help/help_request_screen.dart';
import '../../features/help/volunteer_support_screen.dart';
import '../../features/home/home_providers.dart';
import '../../features/home/home_screen.dart';
import '../../features/map/map_screen.dart';
import '../../features/navigation/active_navigation_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/report/report_screen.dart';
import '../../features/route_comparison/route_comparison_screen.dart';
import '../../features/route_comparison/route_plan.dart';
import '../../features/route_steps/route_steps_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/volunteer/volunteer_screen.dart';
import '../../features/welcome/welcome_screen.dart';
import '../../features/where_am_i/where_am_i_screen.dart';
import '../../features/student/route_found_screen.dart';
import '../../features/student/student_home_screen.dart';
import '../../features/student/student_report_screen.dart';
import '../../features/student/student_settings_screen.dart';
import '../../features/student/voice_destination_screen.dart';
import '../role/student_mode.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/status_line.dart';
import 'app_routes.dart';

/// Uygulamanın adres tablosu.
///
/// - Öğrenci (standart kullanıcı) sade arayüzü kullanır: alt menü yoktur;
///   ana ekran [StudentHomeScreen]'dir. Sekme adreslerine gelirse ana
///   ekrana yönlendirilir.
/// - Gönüllü ve yönetici "/" adresine gelince sekmeli ana sayfaya
///   ([AppRoutes.staffHome]) yönlendirilir. Rol değişince (giriş / çıkış)
///   yönlendirme yeniden değerlendirilir.
/// - Beş sekme (Ana Sayfa, Harita, Bildir, Yardım, Profil) bir
///   [StatefulShellRoute] içindedir: alt menü görünür ve her sekme kendi
///   durumunu (kaydırma, form) korur.
/// - Navigasyon, Neredeyim ve Engel Bildir giriş istemez. "Yardım İste"
///   ([AppRoutes.help]) öğrenci maili ile giriş ister: giriş yoksa sade
///   giriş ekranına ([AppRoutes.studentSignIn]) yönlendirilir.
/// - Diğer ekranlar (hedef seçme, rota, aktif navigasyon, ayarlar…) kök
///   gezginde, sekmelerin ÜSTÜNDE açılır; alt menü görünmez. Böylece aktif
///   navigasyon sırasında yanlışlıkla başka sekmeye geçilip rotadan
///   çıkılamaz. Geri tuşu sekmeye, bıraktığı durumla döner.
final appRouterProvider = Provider<GoRouter>((ref) {
  final staff = ValueNotifier<bool>(!ref.read(isStudentProvider));
  ref.listen<bool>(isStudentProvider, (_, student) => staff.value = !student);
  final router = GoRouter(
    refreshListenable: staff,
    redirect: (context, state) {
      final path = state.uri.path;
      if (staff.value && path == AppRoutes.home) return AppRoutes.staffHome;
      if (!staff.value && _staffTabs.contains(path)) return AppRoutes.home;
      // Akış henüz yayın yapmamış olabilir: servisin anlık kullanıcısı.
      if (path == AppRoutes.help &&
          !canRequestHelp(ref.read(authServiceProvider).currentUser)) {
        return AppRoutes.studentSignIn;
      }
      return null;
    },
    // Açılış ekranı yalnızca ilk açılışta gösterilir. read: rota tablosu
    // açılış tamamlanınca yeniden kurulmasın.
    initialLocation: ref.read(onboardingDoneProvider)
        ? AppRoutes.home
        : AppRoutes.welcome,
    routes: [
      GoRoute(
        path: AppRoutes.welcome,
        builder: (context, state) => const WelcomeScreen(),
        routes: [
          GoRoute(
            path: 'giris',
            builder: (context, state) => SignInScreen(
              role: _roleFromSlug(state.uri.queryParameters['rol']),
              fromWelcome: true,
            ),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const StudentHomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.voiceDestination,
        builder: (context, state) => const VoiceDestinationScreen(),
      ),
      GoRoute(
        path: AppRoutes.routeFound,
        builder: (context, state) {
          final (start, target) = _endpoints(state);
          return target == null
              ? const _MissingSelectionScreen()
              : RouteFoundScreen(targetId: target, startId: start);
        },
      ),
      GoRoute(
        path: AppRoutes.quickReport,
        builder: (context, state) => const StudentReportScreen(),
      ),
      GoRoute(
        path: AppRoutes.studentSettings,
        builder: (context, state) => const StudentSettingsScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => TabShell(shell: shell),
        branches: [
          _tab(AppRoutes.staffHome, const HomeScreen()),
          _tab(AppRoutes.map, const MapScreen()),
          _tab(AppRoutes.report, const ReportScreen()),
          _tab(AppRoutes.helpTab, const VolunteerSupportScreen()),
          _tab(AppRoutes.profile, const ProfileScreen()),
        ],
      ),
      GoRoute(
        path: AppRoutes.pickTarget,
        builder: (context, state) => const LocationPickerScreen.target(),
      ),
      GoRoute(
        path: AppRoutes.pickStart,
        builder: (context, state) {
          final target = state.uri.queryParameters['hedef'];
          return target == null
              ? const _MissingSelectionScreen()
              : LocationPickerScreen.start(targetId: target);
        },
      ),
      GoRoute(
        path: AppRoutes.compare,
        builder: (context, state) {
          final (start, target) = _endpoints(state);
          return start == null || target == null
              ? const _MissingSelectionScreen()
              : RouteComparisonScreen(startId: start, targetId: target);
        },
        routes: [
          GoRoute(
            path: 'adimlar',
            builder: (context, state) {
              final (start, target) = _endpoints(state);
              final kind = RouteKind.fromSlug(state.uri.queryParameters['tur']);
              return start == null || target == null || kind == null
                  ? const _MissingSelectionScreen()
                  : RouteStepsScreen(
                      startId: start,
                      targetId: target,
                      kind: kind,
                    );
            },
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.navigation,
        builder: (context, state) {
          final (start, target) = _endpoints(state);
          final kind = RouteKind.fromSlug(state.uri.queryParameters['tur']);
          return start == null || target == null || kind == null
              ? const _MissingSelectionScreen()
              : ActiveNavigationScreen(
                  startId: start,
                  targetId: target,
                  kind: kind,
                );
        },
      ),
      GoRoute(
        path: AppRoutes.whereAmI,
        builder: (context, state) => const WhereAmIScreen(),
      ),
      GoRoute(
        path: AppRoutes.help,
        builder: (context, state) => const HelpRequestScreen(),
      ),
      GoRoute(
        path: AppRoutes.volunteer,
        builder: (context, state) => const VolunteerScreen(),
      ),
      GoRoute(
        path: AppRoutes.admin,
        builder: (context, state) => const AdminScreen(),
      ),
      GoRoute(
        path: AppRoutes.signIn,
        builder: (context, state) =>
            SignInScreen(role: _roleFromSlug(state.uri.queryParameters['rol'])),
      ),
      GoRoute(
        path: AppRoutes.studentSignIn,
        builder: (context, state) => const StudentSignInScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => SettingsScreen(
          section: SettingsSection.fromSlug(state.uri.queryParameters['bolum']),
        ),
      ),
      GoRoute(
        path: AppRoutes.analytics,
        builder: (context, state) => const AnalyticsScreen(),
      ),
      GoRoute(
        path: AppRoutes.about,
        builder: (context, state) => const AboutScreen(),
      ),
    ],
    errorBuilder: (context, state) => const _MissingSelectionScreen(),
  );
  ref.onDispose(router.dispose);
  ref.onDispose(staff.dispose);
  return router;
});

/// Yalnızca gönüllü ve yöneticinin gördüğü sekme adresleri.
const _staffTabs = {
  AppRoutes.staffHome,
  AppRoutes.map,
  AppRoutes.report,
  AppRoutes.helpTab,
  AppRoutes.profile,
};

StatefulShellBranch _tab(String path, Widget screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (context, state) => screen)],
);

UserRole? _roleFromSlug(String? slug) => switch (slug) {
  'gonullu' => UserRole.volunteer,
  'yonetici' => UserRole.admin,
  _ => null,
};

(String?, String?) _endpoints(GoRouterState state) => (
  state.uri.queryParameters['baslangic'],
  state.uri.queryParameters['hedef'],
);

/// Sekmeler ve alt menü.
class TabShell extends StatelessWidget {
  final StatefulNavigationShell shell;

  const TabShell({super.key, required this.shell});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: AppBottomNav(
        currentIndex: shell.currentIndex,
        // Seçili sekmeye yeniden dokununca o sekmenin başına döner.
        onSelected: (index) =>
            shell.goBranch(index, initialLocation: index == shell.currentIndex),
      ),
    );
  }
}

class _MissingSelectionScreen extends StatelessWidget {
  const _MissingSelectionScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sayfa bulunamadı')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const StatusLine(
            kind: StatusKind.warning,
            text:
                'Bu sayfa için gerekli seçim eksik. Ana sayfaya dönüp '
                'yeniden başla.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => context.go(AppRoutes.home),
            child: const Text('Ana sayfaya dön'),
          ),
        ],
      ),
    );
  }
}
