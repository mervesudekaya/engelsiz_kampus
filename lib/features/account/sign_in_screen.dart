import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/auth/access_policy.dart';
import '../../backend/auth/auth_service.dart';
import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/models/app_user.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/announcer.dart';
import '../../core/widgets/status_line.dart';
import '../home/home_providers.dart';
import 'access_denied_view.dart';

/// Gönüllü ve yönetici girişi. Gönüllüler yalnızca @ogr.kastamonu.edu.tr,
/// yöneticiler yalnızca @kastamonu.edu.tr ile girer; panele girmek için
/// ayrıca mail doğrulanmış ve rol Firestore'da tanımlı olmalı. Demo
/// modunda e-posta yerine demo rolü seçilir.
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
  String? _info;

  AccountKind get _kind => switch (widget.role) {
    UserRole.volunteer => AccountKind.student,
    UserRole.admin => AccountKind.staff,
    _ => AccountKind.any,
  };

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
      _info = null;
    });
    try {
      await action();
    } on AuthFailure catch (e) {
      _error = e.message;
    } catch (e) {
      _error = 'Beklenmeyen hata: $e';
    }
    // Hata mesajları sesli de okunur.
    final error = _error;
    if (error != null) ref.read(announcerProvider).say(error);
    if (mounted) setState(() => _busy = false);
  }

  /// Giriş yapıldı ama panele girilemiyorsa (doğrulanmamış mail, rol yok)
  /// neden açıklanır ve ekran kapanmaz.
  Future<void> _afterSignIn() async {
    final role = widget.role;
    if (role == null) return;
    final user = ref.read(authServiceProvider).currentUser;
    final denial = role == UserRole.admin
        ? adminAccess(user)
        : volunteerAccess(user);
    if (denial != null) {
      final text = accessDenialText(
        role == UserRole.admin ? Panel.admin : Panel.volunteer,
        denial,
      );
      ref.read(announcerProvider).say(text);
      setState(() => _info = text);
      return;
    }
    await _finishRoleSignIn();
  }

  Future<void> _register() async {
    await ref
        .read(authServiceProvider)
        .registerStudent(_email.text, _password.text);
    const text =
        'Hesabın açıldı. Mailine doğrulama bağlantısı gönderdik. '
        'Bağlantıya dokunduktan sonra gönüllü rolün kampüs yönetimi '
        'tarafından tanımlanınca gönüllü paneline girebilirsin.';
    ref.read(announcerProvider).say(text);
    if (mounted) setState(() => _info = text);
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
                          'kullanıyorsun.'
                    : 'Giriş yapıldı: ${user.email ?? user.displayName ?? ''} '
                          '(${user.role.label}).',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const StatusLine(
              kind: StatusKind.info,
              text:
                  'Yol tarifi, Neredeyim ve Engel Bildir için giriş gerekmez. '
                  'Gönüllüler @ogr.kastamonu.edu.tr, yöneticiler '
                  '@kastamonu.edu.tr uzantılı mail kullanır. Panele girmek '
                  'için mailin doğrulanmalı ve rolün kampüs yönetimi '
                  'tarafından tanımlanmış olmalı.',
            ),
            if (demo && widget.role != null) ...[
              const SectionHeader('Demo modu'),
              const StatusLine(
                kind: StatusKind.info,
                icon: Icons.science_outlined,
                text:
                    'Firebase yapılandırılmadığı için gerçek hesap yok. Ekranları '
                    'denemek için demo kişisiyle devam edebilirsin.',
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
                    'seç; her rol ayrı bir demo kişisidir.',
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
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: switch (_kind) {
                    AccountKind.student => 'Öğrenci mailin',
                    AccountKind.staff => 'Kurum mailin',
                    AccountKind.any => 'Üniversite mailin',
                  },
                  hintText: switch (_kind) {
                    AccountKind.student => 'numaran@ogr.kastamonu.edu.tr',
                    AccountKind.staff => 'adin.soyadin@kastamonu.edu.tr',
                    AccountKind.any => '…@ogr.kastamonu.edu.tr',
                  },
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(labelText: 'Şifren'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                        await auth.signInWithEmail(
                          _email.text,
                          _password.text,
                          kind: _kind,
                        );
                        await _afterSignIn();
                      }),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                ),
                child: Text(_busy ? 'Giriş yapılıyor…' : 'Giriş yap'),
              ),
              // Gönüllü hesabını öğrenci kendisi açar; yönetici hesapları
              // yalnızca kampüs yönetimince açılır.
              if (widget.role == UserRole.volunteer) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _busy ? null : () => _run(_register),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(64),
                  ),
                  child: const Text(
                    'Hesabın yok mu? Öğrenci mailinle kayıt ol',
                  ),
                ),
              ],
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
            if (_info != null)
              Semantics(
                liveRegion: true,
                child: StatusLine(kind: StatusKind.info, text: _info!),
              ),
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
