import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Ana kart: temadaki gradyan zemin (normalde koyu turkuazdan maviye),
/// beyaz yazı ve ikon, 24 köşe yarıçapı, yumuşak gölge.
///
/// İçindeki metinler ve ikonlar otomatik olarak [AppDesign.onHero]
/// rengini alır.
class HeroCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Verilirse kartın tamamı dokunulabilir olur (dalga efekti dahil).
  /// Ekran okuyucu etiketini çağıran [Semantics] ile verir.
  final VoidCallback? onTap;

  const HeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.s3),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final design = AppDesign.of(context);
    final radius = BorderRadius.circular(AppRadius.card);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: design.heroGradient,
        borderRadius: radius,
        boxShadow: design.cardShadow,
        border: design.heroBorder == BorderSide.none
            ? null
            : Border.fromBorderSide(design.heroBorder),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: IconTheme.merge(
          data: IconThemeData(color: design.onHero),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: design.onHero),
            child: onTap == null
                ? Padding(padding: padding, child: child)
                : InkWell(
                    onTap: onTap,
                    child: Padding(padding: padding, child: child),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Ana karttaki beyaz buton (ör. "Sesli Dinle"): beyaz zemin, mavi yazı,
/// en az 56 dp yükseklik.
class HeroButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final String? semanticsLabel;

  const HeroButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.semanticsLabel,
  });

  @override
  Widget build(BuildContext context) {
    final design = AppDesign.of(context);
    final style = FilledButton.styleFrom(
      backgroundColor: design.heroButtonBackground,
      foregroundColor: design.heroButtonForeground,
      disabledBackgroundColor: design.heroButtonBackground.withValues(
        alpha: 0.85,
      ),
      disabledForegroundColor: design.heroButtonForeground,
      minimumSize: const Size.fromHeight(56),
      textStyle: Theme.of(context).textTheme.labelLarge
          ?.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
    );
    final text = Text(label, semanticsLabel: semanticsLabel);
    return icon == null
        ? FilledButton(onPressed: onPressed, style: style, child: text)
        : FilledButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon),
            label: text,
          );
  }
}
