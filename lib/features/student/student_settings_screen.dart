import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_routes.dart';
import '../../core/widgets/simple_page.dart';
import '../settings/settings_screen.dart';

/// Öğrencinin Ayarlar menüsü: dört büyük düğme. Her biri ayarların bir
/// bölümünü açar; "Diğer ayarlar" titreşim, gizlilik, gönüllü / yönetici
/// girişi ve Hakkında'yı içerir.
class StudentSettingsScreen extends StatelessWidget {
  const StudentSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void open(SettingsSection section) =>
        context.push(AppRoutes.settingsSection(section.slug));
    return SimplePage(
      title: 'Ayarlar',
      children: [
        Expanded(
          child: BigButtonColumn(
            fill: true,
            buttons: [
              BigButton(
                label: 'Ses',
                icon: Icons.record_voice_over_outlined,
                semanticsLabel: 'Ses. Konuşma hızı ve sesi deneme.',
                onPressed: () => open(SettingsSection.sound),
              ),
              BigButton(
                label: 'Görünüm',
                icon: Icons.text_fields,
                semanticsLabel: 'Görünüm. Yazı boyutu, yüksek kontrast, tema.',
                onPressed: () => open(SettingsSection.accessibility),
              ),
              BigButton(
                label: 'Rota Tercihleri',
                icon: Icons.alt_route,
                semanticsLabel:
                    'Rota tercihleri. Merdivenden kaçınma ve navigasyon.',
                onPressed: () => open(SettingsSection.route),
              ),
              BigButton(
                label: 'Diğer Ayarlar',
                icon: Icons.more_horiz,
                semanticsLabel:
                    'Diğer ayarlar. Titreşim, gizlilik, gönüllü ve yönetici '
                    'girişi, hakkında.',
                onPressed: () => context.push(AppRoutes.settings),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
