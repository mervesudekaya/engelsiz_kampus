import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/auth/auth_service.dart';
import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/models/app_user.dart';
import '../../core/router/app_routes.dart';
import '../../core/widgets/status_line.dart';
import '../home/home_providers.dart';

/// Gönüllü ve yönetici girişi. Standart kullanıcının girişe ihtiyacı yok
/// (anonim). Demo modunda e-posta yerine demo rolü seçilir.
class SignInScreen extends ConsumerStatefulWidget {
  /// "Gönüllü Girişi" / "Yönetici Girişi" ile gelindiyse istenen rol.
  /// Giriş başarılı olunca ekran kapanır. null ise (ayarlardan açıldıysa)
  /// ekran eskisi gibi oturumu yönetir.
  final UserRole? role;

  /// Açılış ekranından gelindi: giriş sonrası ana sayfaya geçilir. Değilse
  /// (Profil sekmesi) bir önceki ekrana dönülür.
  final bool fromWelcome;

  const SignInScreen({super.key, this.role, this.fromWelcome = false});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AuthFailure catch (e) {
      _error = e.message;
    } catch (e) {
      _error = 'Beklenmeyen hata: $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Rol belirtilerek gelindiyse giriş sonrası: açılıştan gelindiyse açılış
  /// tamamlanır ve ana sayfaya geçilir; Profil'den gelindiyse geri dönülür.
  Future<void> _finishRoleSignIn() async {
    if (widget.fromWelcome) {
      await ref.read(onboardingDoneProvider.notifier).complete();
      if (mounted) context.go(AppRoutes.home);
    } else if (mounted) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.profile);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final demo = ref.watch(backendModeProvider).isDemo;
    final user = ref.watch(currentUserProvider).value;
    final auth = ref.read(authServiceProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(switch (widget.role) {
          UserRole.volunteer => 'Gönüllü Girişi',
          UserRole.admin => 'Yönetici Girişi',
          _ => 'Gönüllü / yönetici girişi',
        }),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Semantics(
              liveRegion: true,
              child: StatusLine(
                kind: StatusKind.info,
                icon: Icons.person_outline,
                text: user == null
                    ? 'Oturum açık değil.'
                    : user.isAnonymous
                    ? 'Standart kullanıcı olarak (üyeliksiz) '
                          'kullanıyorsunuz.'
                    : 'Giriş yapıldı: ${user.email ?? user.displayName ?? ''} '
                          '(${user.role.label}).',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const StatusLine(
              kind: StatusKind.info,
              text:
                  'Uygulamayı kullanmak için giriş gerekmez. Bu ekran yalnızca '
                  'gönüllüler ve yöneticiler içindir. Roller kampüs yönetimi '
                  'tarafından verilir.',
            ),
            if (demo && widget.role != null) ...[
              const SectionHeader('Demo modu'),
              const StatusLine(
                kind: StatusKind.info,
                icon: Icons.science_outlined,
                text:
                    'Firebase yapılandırılmadığı için gerçek hesap yok. Ekranları '
                    'denemek için demo kişisiyle devam edebilirsiniz.',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  (auth as DemoAuthService).switchRole(widget.role!);
                  await _finishRoleSignIn();
                },
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                ),
                child: Text('Demo: ${widget.role!.label} olarak devam et'),
              ),
            ] else if (demo) ...[
              const SectionHeader('Demo rolü'),
              const StatusLine(
                kind: StatusKind.info,
                icon: Icons.science_outlined,
                text:
                    'Demo modunda hesap yok. Ekranları denemek için bir rol '
                    'seçin; her rol ayrı bir demo kişisidir.',
              ),
              RadioGroup<UserRole>(
                groupValue: user?.role,
                onChanged: (role) {
                  if (role != null) {
                    (auth as DemoAuthService).switchRole(role);
                  }
                },
                child: Column(
                  children: [
                    for (final role in UserRole.values)
                      RadioListTile<UserRole>(
                        value: role,
                        title: Text(role.label),
                      ),
                  ],
                ),
              ),
            ] else if (user == null || user.isAnonymous) ...[
              const SectionHeader('E-posta ile giriş'),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'E-posta'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(labelText: 'Şifre'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                        await auth.signInWithEmail(_email.text, _password.text);
                        if (widget.role != null) await _finishRoleSignIn();
                      }),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                ),
                child: Text(_busy ? 'Giriş yapılıyor…' : 'Giriş yap'),
              ),
            ] else ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _busy ? null : () => _run(auth.signOut),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                ),
                child: const Text('Çıkış yap'),
              ),
            ],
            if (_error != null)
              Semantics(
                liveRegion: true,
                child: StatusLine(kind: StatusKind.warning, text: _error!),
              ),
          ],
        ),
      ),
    );
  }
}
