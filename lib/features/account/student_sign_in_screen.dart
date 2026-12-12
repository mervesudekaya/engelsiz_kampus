import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/auth/access_policy.dart';
import '../../backend/auth/auth_service.dart';
import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/announcer.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/simple_page.dart';
import '../../core/widgets/status_line.dart';
import '../help/safety_call_button.dart';

/// Öğrenci giriş ekranının metinleri (testler de kullanır).
abstract final class StudentSignInTexts {
  static const title = 'Yardım için giriş yap';
  static const intro =
      'Yardım isteyebilmen için öğrenci mailinle giriş yapman gerekiyor. '
      'Yol tarifi, Neredeyim ve Engel Bildir için giriş gerekmez.';
  static const demoNote =
      'Demo: giriş simüle edilir. Gerçek hesap açılmaz, şifren hiçbir yere '
      'gönderilmez.';
  static const emailLabel = 'Öğrenci mailin';
  static const emailHint = 'numaran@ogr.kastamonu.edu.tr';
  static const passwordLabel = 'Şifren';
  static const signIn = 'Giriş Yap';
  static const register = 'Kayıt Ol';
  static const toRegister = 'Hesabın yok mu? Kayıt ol';
  static const toSignIn = 'Hesabın var mı? Giriş yap';
}

/// "Yardım İste" için sade, sesli giriş / kayıt ekranı. Yalnızca
/// @ogr.kastamonu.edu.tr kabul edilir; hata mesajları ekranda gösterilir ve
/// sesli okunur. Giriş bitince doğrudan yardım akışına geçilir (bu ekran
/// yığından çıkar; geri tuşu ana ekrana döner).
class StudentSignInScreen extends ConsumerStatefulWidget {
  const StudentSignInScreen({super.key});

  @override
  ConsumerState<StudentSignInScreen> createState() =>
      _StudentSignInScreenState();
}

class _StudentSignInScreenState extends ConsumerState<StudentSignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _registering = false;
  bool _showPassword = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final auth = ref.read(authServiceProvider);
    final announcer = ref.read(announcerProvider);
    final demo = ref.read(backendModeProvider).isDemo;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_registering) {
        await auth.registerStudent(_email.text, _password.text);
      } else {
        await auth.signInWithEmail(
          _email.text,
          _password.text,
          kind: AccountKind.student,
        );
      }
    } on AuthFailure catch (e) {
      _fail(e.message);
      return;
    } catch (e) {
      _fail('Giriş yapılamadı. İnternet bağlantını kontrol et.');
      return;
    }
    announcer.say(switch ((demo, _registering)) {
      (true, true) =>
        'Demo: hesap açılışı simüle edildi. Yardım ekranı açılıyor.',
      (true, false) => 'Demo: giriş simüle edildi. Yardım ekranı açılıyor.',
      (false, true) =>
        'Hesabın açıldı. Mailine doğrulama bağlantısı gönderdik. Yardım '
            'ekranı açılıyor.',
      (false, false) => 'Giriş yapıldı. Yardım ekranı açılıyor.',
    });
    if (mounted) context.pushReplacement(AppRoutes.help);
  }

  void _fail(String message) {
    ref.read(announcerProvider).say(message);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = message;
      });
    }
  }

  void _toggleMode() => setState(() {
    _registering = !_registering;
    _error = null;
  });

  InputDecoration _decoration(String label, {String? hint, Widget? suffix}) =>
      InputDecoration(
        // En az 64 dp yükseklik (öğrenci ekranlarındaki kural).
        constraints: const BoxConstraints(minHeight: 64),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 20,
        ),
        labelText: label,
        hintText: hint,
        suffixIcon: suffix,
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final demo = ref.watch(backendModeProvider).isDemo;
    final error = _error;
    return SimplePage(
      title: StudentSignInTexts.title,
      fill: false,
      // Giriş beklerken de güvenliğe ulaşılabilir.
      pinned: const SafetyCallButton(),
      subtitle: Text(
        StudentSignInTexts.intro,
        style: theme.textTheme.bodyLarge,
      ),
      children: [
        if (demo) ...[
          clampLargeText(
            child: const StatusLine(
              kind: StatusKind.info,
              icon: Icons.science_outlined,
              text: StudentSignInTexts.demoNote,
            ),
          ),
          const SizedBox(height: AppSpace.s2),
        ],
        // Ekran açılınca klavye kendiliğinden açılmaz: önce başlık okunur.
        clampLargeText(
          child: TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            style: theme.textTheme.titleLarge,
            decoration: _decoration(
              StudentSignInTexts.emailLabel,
              hint: StudentSignInTexts.emailHint,
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s2),
        clampLargeText(
          child: TextField(
            controller: _password,
            obscureText: !_showPassword,
            autofillHints: [
              _registering ? AutofillHints.newPassword : AutofillHints.password,
            ],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _busy ? null : _submit(),
            style: theme.textTheme.titleLarge,
            decoration: _decoration(
              StudentSignInTexts.passwordLabel,
              hint: _registering ? 'En az 6 karakter' : null,
              suffix: IconButton(
                iconSize: 28,
                constraints: const BoxConstraints(
                  minWidth: simpleMinTarget,
                  minHeight: simpleMinTarget,
                ),
                tooltip: _showPassword ? 'Şifreyi gizle' : 'Şifreyi göster',
                icon: Icon(
                  _showPassword ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
            ),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: AppSpace.s2),
          Semantics(
            liveRegion: true,
            child: clampLargeText(
              child: StatusLine(kind: StatusKind.warning, text: error),
            ),
          ),
        ],
        const SizedBox(height: AppSpace.s2),
        BigButton(
          label: _busy
              ? (_registering ? 'Hesap açılıyor…' : 'Giriş yapılıyor…')
              : (_registering
                    ? StudentSignInTexts.register
                    : StudentSignInTexts.signIn),
          icon: _registering ? Icons.person_add_alt_1 : Icons.login,
          tone: BigButtonTone.hero,
          onPressed: _busy ? null : _submit,
        ),
        const SizedBox(height: AppSpace.s2),
        BigButton(
          label: _registering
              ? StudentSignInTexts.toSignIn
              : StudentSignInTexts.toRegister,
          icon: _registering ? Icons.login : Icons.person_add_alt_1,
          tone: BigButtonTone.outlined,
          onPressed: _busy ? null : _toggleMode,
        ),
      ],
    );
  }
}
