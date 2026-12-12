import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/services/service_providers.dart';
import 'core/settings/app_settings.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_shell.dart';

class EngelsizKampusApp extends ConsumerWidget {
  const EngelsizKampusApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(appRouterProvider);
    // Ses ve titreşim ayarları uygulama genelindeki servislere uygulanır.
    ref.read(hapticServiceProvider).enabled = settings.vibrationEnabled;
    ref.read(ttsServiceProvider).setRate(settings.speechRate);

    return MaterialApp.router(
      title: 'Engelsiz Kampüs',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      // Sistem etiketleri (ör. "Dismiss" yerine "Kapat") Türkçe olsun.
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Telefon karanlık modda olsa da uygulama açık zeminle açılır.
      themeMode: ThemeMode.light,
      theme: settings.highContrast
          ? AppTheme.highContrastLight()
          : AppTheme.light(),
      // Sistemin yüksek kontrast ayarı açıkken de kullanılır.
      highContrastTheme: AppTheme.highContrastLight(),
      builder: (context, child) {
        // Uygulama içi yazı boyutu, sistem yazı boyutunun üzerine çarpılır.
        final systemScaler = MediaQuery.textScalerOf(context);
        final scaler = settings.textScale == 1.0
            ? systemScaler
            : TextScaler.linear(systemScaler.scale(1) * settings.textScale);
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: scaler),
          child: AppShell(child: child ?? const SizedBox.shrink()),
        );
      },
    );
  }
}
