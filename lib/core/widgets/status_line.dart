import 'package:material_ui/material_ui.dart';

enum StatusKind { good, warning, info }

/// İkon + yazı ile bir durumu gösterir. Durum hiçbir zaman yalnızca
/// renkle anlatılmaz: ikon şekli ve yazı da farklıdır. İkon dekoratiftir,
/// ekran okuyucu yalnızca yazıyı okur.
class StatusLine extends StatelessWidget {
  final StatusKind kind;
  final String text;

  /// Varsayılan ikon yerine kullanılacak ikon.
  final IconData? icon;

  final TextStyle? style;

  const StatusLine({
    super.key,
    required this.kind,
    required this.text,
    this.icon,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (defaultIcon, color) = switch (kind) {
      StatusKind.good => (Icons.check_circle_outline, scheme.primary),
      StatusKind.warning => (Icons.warning_amber_rounded, scheme.error),
      StatusKind.info => (Icons.info_outline, scheme.onSurfaceVariant),
    };
    final textStyle = style ?? Theme.of(context).textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon ?? defaultIcon, color: color, size: 22),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: textStyle)),
        ],
      ),
    );
  }
}

/// Ekran okuyucuda başlık olarak duyurulan bölüm başlığı.
class SectionHeader extends StatelessWidget {
  final String text;

  const SectionHeader(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleLarge),
      ),
    );
  }
}
