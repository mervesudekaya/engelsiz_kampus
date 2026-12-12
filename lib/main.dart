import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'backend/backend_mode.dart';
import 'core/settings/app_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Ayarlar ilk karede doğru olsun diye uygulama açılmadan önce okunur.
  final prefs = await SharedPreferences.getInstance();
  // Firebase yapılandırılmamışsa (ya da başlatılamazsa) demo modunda
  // devam edilir; bildirim ve yardım akışı yalnızca bu telefonda çalışır.
  final backend = await initializeBackend();
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        backendModeProvider.overrideWithValue(backend),
      ],
      child: const EngelsizKampusApp(),
    ),
  );
}
