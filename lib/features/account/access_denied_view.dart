import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/auth/access_policy.dart';
import '../../backend/auth/auth_service.dart';
import '../../backend/backend_providers.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/announcer.dart';
import '../../core/widgets/status_line.dart';

/// Hangi panelin kapısı.
enum Panel { volunteer, admin }

/// Panele girilemeyince gösterilecek açıklama (sesli de okunur).
String accessDenialText(Panel panel, AccessDenial denial) =>
    switch ((panel, denial)) {
      (Panel.volunteer, AccessDenial.notSignedIn) =>
        'Bu ekran gönüllüler içindir. Öğrenci mailinle '
            '(@ogr.kastamonu.edu.tr) giriş yap.',
      (Panel.volunteer, AccessDenial.wrongDomain) =>
        'Gönüllü olmak için @ogr.kastamonu.edu.tr uzantılı öğrenci mailinle '
            'giriş yapmalısın.',
      (Panel.volunteer, AccessDenial.notVerified) =>
        'Gönüllü paneline girmek için mailini doğrulaman gerekiyor. '
            'Mailine gelen bağlantıya dokun, sonra "Doğruladım, kontrol et" '
            'düğmesini seç.',
      (Panel.volunteer, AccessDenial.noRole) =>
        'Hesabında gönüllü rolü tanımlı değil. Gönüllü rolü kampüs '
            'yönetimi tarafından verilir.',
      (Panel.volunteer, AccessDenial.suspended) =>
        'Gönüllü hesabın Engelli Öğrenci Birimi tarafından pasife alındı. '
            'Bu sürede sana yardım talebi gelmez. Bilgi için birimle '
            'iletişime geç.',
      // Yönetici hesabı pasife alınamaz; yine de açık bir metin.
      (Panel.admin, AccessDenial.suspended) =>
        'Bu hesap pasife alınmış. Bilgi için kampüs yönetimiyle iletişime '
            'geç.',
      (Panel.admin, AccessDenial.notSignedIn) =>
        'Bu ekran yalnızca yöneticiler içindir. Kurum mailinle '
            '(@kastamonu.edu.tr) giriş yap.',
      (Panel.admin, AccessDenial.wrongDomain) =>
        'Yönetici hesabı @kastamonu.edu.tr uzantılı kurum maili olmalı.',
      (Panel.admin, AccessDenial.notVerified) =>
        'Yönetici paneline girmek için mailini doğrulaman gerekiyor. '
            'Mailine gelen bağlantıya dokun, sonra "Doğruladım, kontrol et" '
            'düğmesini seç.',
      (Panel.admin, AccessDenial.noRole) =>
        'Hesabında yönetici rolü tanımlı değil. Yönetici rolü yalnızca '
            'kampüs yönetimi tarafından verilir.',
    };

/// Panele girilemeyince: neden, ve elden geleni (giriş, doğrulama maili,
/// doğrulamayı yeniden kontrol).
class AccessDeniedView extends ConsumerStatefulWidget {
  final Panel panel;
  final AccessDenial denial;

  const AccessDeniedView({
    super.key,
    required this.panel,
    required this.denial,
  });

  @override
  ConsumerState<AccessDeniedView> createState() => _AccessDeniedViewState();
}

class _AccessDeniedViewState extends ConsumerState<AccessDeniedView> {
  String? _message;
  bool _busy = false;

  Future<void> _run(Future<String> Function() action) async {
    setState(() => _busy = true);
    String message;
    try {
      message = await action();
    } on AuthFailure catch (e) {
      message = e.message;
    } catch (_) {
      message = 'İşlem yapılamadı. İnternet bağlantını kontrol et.';
    }
    ref.read(announcerProvider).say(message);
    if (mounted) {
      setState(() {
        _busy = false;
        _message = message;
      });
    }
  }

  Future<String> _resend() async {
    await ref.read(authServiceProvider).sendEmailVerification();
    return 'Doğrulama maili yeniden gönderildi.';
  }

  Future<String> _check() async {
    final user = await ref.read(authServiceProvider).reloadUser();
    return user?.emailVerified ?? false
        ? 'Mailin doğrulandı.'
        : 'Mailin henüz doğrulanmamış görünüyor.';
  }

  @override
  Widget build(BuildContext context) {
    final message = _message;
    final verify = widget.denial == AccessDenial.notVerified;
    final suspended = widget.denial == AccessDenial.suspended;
    final signInSlug = widget.panel == Panel.admin ? 'yonetici' : 'gonullu';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Semantics(
          liveRegion: true,
          child: StatusLine(
            kind: StatusKind.warning,
            icon: Icons.lock_outline,
            text: accessDenialText(widget.panel, widget.denial),
          ),
        ),
        if (message != null)
          Semantics(
            liveRegion: true,
            child: StatusLine(kind: StatusKind.info, text: message),
          ),
        const SizedBox(height: 16),
        if (verify) ...[
          FilledButton(
            onPressed: _busy ? null : () => _run(_check),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Doğruladım, kontrol et'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _busy ? null : () => _run(_resend),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Doğrulama mailini yeniden gönder'),
          ),
        ] else if (!suspended)
          FilledButton(
            onPressed: () => context.push(AppRoutes.signInAs(signInSlug)),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Giriş ekranına git'),
          ),
      ],
    );
  }
}
