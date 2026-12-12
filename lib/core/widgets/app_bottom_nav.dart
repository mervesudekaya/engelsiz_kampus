import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Alt menüdeki bir sekme.
class NavTab {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const NavTab(this.label, this.icon, this.selectedIcon);
}

/// Uygulamanın beş sekmesi, soldan sağa.
const appTabs = [
  NavTab('Ana Sayfa', Icons.home_outlined, Icons.home),
  NavTab('Harita', Icons.navigation_outlined, Icons.navigation),
  NavTab('Bildir', Icons.flag_outlined, Icons.flag),
  NavTab('Yardım', Icons.help_outline, Icons.help),
  NavTab('Profil', Icons.person_outline, Icons.person),
];

/// "2." -> "2.'si" (Türkçe sıra sayısı + iyelik eki: ikincisi, üçüncüsü).
String turkishOrdinalOf(int n) {
  const suffixes = {
    1: 'si', 2: 'si', 3: 'sü', 4: 'sü', 5: 'si', //
    6: 'sı', 7: 'si', 8: 'si', 9: 'su', 0: 'u',
  };
  return "$n.'${suffixes[n % 10]}";
}

/// Ekran okuyucunun bir sekme için okuyacağı etiket, ör.
/// "Harita, sekme, 5 sekmeden 2.'si". Seçili durumu ("seçili") ekran
/// okuyucu [Semantics.selected] bayrağından kendisi ekler.
String tabSemanticsLabel(String label, int index, int count) =>
    '$label, sekme, $count sekmeden ${turkishOrdinalOf(index + 1)}';

/// Alt menü: beyaz zemin, üstte ince ayırıcı. Seçili sekme renkli, kalın
/// yazılı ve ikonunun üstünde kısa bir gösterge çizgisi taşır; böylece
/// seçim renk dışında şekil ve yazı kalınlığıyla da belli olur.
class AppBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final List<NavTab> tabs;

  const AppBottomNav({
    super.key,
    required this.currentIndex,
    required this.onSelected,
    this.tabs = appTabs,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: _NavItem(
                  tab: tabs[i],
                  selected: i == currentIndex,
                  semanticsLabel: tabSemanticsLabel(
                    tabs[i].label,
                    i,
                    tabs.length,
                  ),
                  onTap: () => onSelected(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final NavTab tab;
  final bool selected;
  final String semanticsLabel;
  final VoidCallback onTap;

  const _NavItem({
    required this.tab,
    required this.selected,
    required this.semanticsLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final design = AppDesign.of(context);
    final color = selected
        ? design.navSelected
        : theme.colorScheme.onSurfaceVariant;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: semanticsLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s1),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Gösterge çizgisi: seçili değilken de yer kaplar ki ikonlar
                // zıplamasın.
                Container(
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(
                    color: selected ? color : Colors.transparent,
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Icon(
                  selected ? tab.selectedIcon : tab.icon,
                  color: color,
                  size: 26,
                ),
                const SizedBox(height: 2),
                Text(
                  tab.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  // Alt menü yazısı en fazla 1.3 kat büyür; beş sekme dar
                  // ekranda sığsın. Ekran okuyucu tam etiketi okur.
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.3),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
