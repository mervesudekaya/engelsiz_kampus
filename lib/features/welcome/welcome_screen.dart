import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_providers.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_logo.dart';
import '../home/home_providers.dart';

/// İlk açılışta gösterilen karşılama ekranı. Tek büyük eylem "Hemen Başla"
/// (anonim giriş, doğrudan ana sayfa); gönüllü ve yönetici girişi küçük
/// metin butonlarıdır. Bir kez geçildikten sonra bir daha gösterilmez.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    // Anonim giriş arka planda sürer; ana sayfa beklemeden açılır.
    unawaited(
      ref
          .read(authServiceProvider)
          .ensureSignedIn()
          .then<void>((_) {}, onError: (Object _) {}),
    );
    await ref.read(onboardingDoneProvider.notifier).complete();
    if (context.mounted) context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s3,
              vertical: AppSpace.s4,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - AppSpace.s4 * 2,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: AppLogo(height: 120)),
                      const SizedBox(height: AppSpace.s3),
                      Semantics(
                        header: true,
                        child: Text(
                          'Engelsiz Kampüs',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineLarge,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s1),
                      Text(
                        'Kastamonu Üniversitesi Kuzeykent Kampüsü',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s6),
                      FilledButton(
                        onPressed: () => _start(context, ref),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(72),
                          textStyle: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text(
                          'Hemen Başla',
                          semanticsLabel:
                              'Hemen başla. Üye olmadan ana sayfaya geçer.',
                        ),
                      ),
                      const SizedBox(height: AppSpace.s3),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: AppSpace.s2,
                        runSpacing: AppSpace.s1,
                        children: [
                          _SmallTextButton(
                            label: 'Gönüllü Girişi',
                            onPressed: () => context.push(
                              AppRoutes.welcomeSignIn('gonullu'),
                            ),
                          ),
                          _SmallTextButton(
                            label: 'Yönetici Girişi',
                            onPressed: () => context.push(
                              AppRoutes.welcomeSignIn('yonetici'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallTextButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _SmallTextButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      child: Text(label),
    );
  }
}
