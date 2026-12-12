import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Sekme ekranlarının üstündeki büyük, kalın başlık (ör. "Harita & Rota").
class TabPageTitle extends StatelessWidget {
  final String text;

  const TabPageTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Text(
        text,
        style: theme.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          color: theme.colorScheme.onSurface,
        ),
      ),
    );
  }
}

/// Rozet tonu: renk tek başına anlam taşımaz, rozet her zaman ikon ve
/// yazı da içerir.
enum BadgeTone { good, neutral, off }

/// Küçük yuvarlak durum rozeti (ör. "GPS Aktif", "3 Müsait").
class StatusBadge extends StatelessWidget {
  final IconData icon;
  final String text;
  final BadgeTone tone;

  /// Ekran okuyucunun okuyacağı cümle; verilmezse [text].
  final String? semanticsLabel;

  /// Değişince ekran okuyucu yeni değeri duyursun mu?
  final bool liveRegion;

  const StatusBadge({
    super.key,
    required this.icon,
    required this.text,
    this.tone = BadgeTone.neutral,
    this.semanticsLabel,
    this.liveRegion = false,
  });

  @override
  Widget build(BuildContext context) {
    final design = AppDesign.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (tone) {
      BadgeTone.good => (
        design.goodBadgeBackground,
        design.goodBadgeForeground,
      ),
      BadgeTone.off => (design.offBadgeBackground, design.offBadgeForeground),
      BadgeTone.neutral => (scheme.surfaceContainerHighest, scheme.onSurface),
    };
    return Semantics(
      container: true,
      label: semanticsLabel ?? text,
      liveRegion: liveRegion,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.badge),
          border: Border.all(color: foreground.withValues(alpha: 0.4)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s1 + 4,
            vertical: AppSpace.s1 - 2,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: foreground),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  text,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Liste satırı kartı: ikon, başlık, isteğe bağlı alt yazı ve ok.
class ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? semanticsLabel;
  final VoidCallback onTap;

  const ActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.semanticsLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      container: true,
      button: true,
      label: semanticsLabel ?? (subtitle == null ? title : '$title. $subtitle'),
      onTap: onTap,
      excludeSemantics: true,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s2,
                vertical: AppSpace.s1 + 4,
              ),
              child: Row(
                children: [
                  Icon(icon, size: 28, color: scheme.primary),
                  const SizedBox(width: AppSpace.s2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleMedium),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bölüm başlığı (ör. "Son hedefler").
class SectionTitle extends StatelessWidget {
  final String text;

  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}
