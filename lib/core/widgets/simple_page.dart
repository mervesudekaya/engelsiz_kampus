import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Öğrenci ekranlarında dokunma alanlarının en küçük boyutu (64 x 64 dp).
const double simpleMinTarget = 64;

/// Zaten büyük olan yazılar (başlık, büyük düğme) en fazla bu kadar büyür.
/// Uygulama içi %150 ile sistem %200 çarpılınca 3 kat olur; 24 sp'lik
/// düğme yazısı 72 sp'ye çıkıp sözcükler ortadan bölünür. Android 14'ün
/// doğrusal olmayan yazı büyütmesi gibi: küçük metin tam büyür, büyük
/// metin daha az.
const double largeTextMaxScale = 1.8;

/// Yazı bu kattan büyükse "büyük yazı" düzeni kullanılır (ör. "Yardım
/// İste" ekranın altına sabitlenir).
const double largeTextLayoutThreshold = 1.3;

bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > largeTextLayoutThreshold;

/// Büyük yazıları [largeTextMaxScale] ile sınırlar.
Widget clampLargeText({required Widget child}) =>
    MediaQuery.withClampedTextScaling(
      maxScaleFactor: largeTextMaxScale,
      child: child,
    );

/// Sade ekran iskeleti (öğrenci arayüzü).
///
/// - Ekran okuyucu önce [title]'ı (ekranın amacı, tek cümle) okur, sonra
///   içeriği, en son sol üstteki büyük "Geri" düğmesini.
/// - [fill] true ise [children] ekranı doldurur ([Expanded] kullanılabilir);
///   yazı çok büyükse taşmak yerine kaydırılır. false ise liste olarak
///   dizilir (hedef listesi gibi).
class SimplePage extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final bool showBack;

  /// Geri düğmesi; verilmezse bir önceki ekrana dönülür.
  final VoidCallback? onBack;
  final bool fill;

  /// Başlığın altında, içerikten önce okunan ek cümle (ör. durum).
  final Widget? subtitle;

  /// Kaydırılan alanın altında, ekrana sabit duran öğe (ör. büyük yazıda
  /// "Yardım İste"). Her zaman görünür ve ulaşılabilir.
  final Widget? pinned;

  const SimplePage({
    super.key,
    required this.title,
    required this.children,
    this.showBack = true,
    this.onBack,
    this.fill = true,
    this.subtitle,
    this.pinned,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final back = showBack
        ? Semantics(
            sortKey: const OrdinalSortKey(3),
            container: true,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: BigBackButton(
                onPressed: onBack ?? () => Navigator.of(context).maybePop(),
              ),
            ),
          )
        : null;
    final heading = Semantics(
      sortKey: const OrdinalSortKey(0),
      container: true,
      header: true,
      namesRoute: true,
      child: clampLargeText(
        child: Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
    final sub = subtitle == null
        ? null
        : Semantics(
            sortKey: const OrdinalSortKey(1),
            container: true,
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpace.s1),
              child: clampLargeText(child: subtitle!),
            ),
          );
    Widget body(List<Widget> items) => Semantics(
      sortKey: const OrdinalSortKey(2),
      container: true,
      explicitChildNodes: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: items,
      ),
    );
    final head = <Widget>[
      ?back,
      if (back != null) const SizedBox(height: AppSpace.s1),
      heading,
      ?sub,
      const SizedBox(height: AppSpace.s2),
    ];

    final Widget content = fill
        ? LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpace.s2),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 2 * AppSpace.s2).clamp(
                    0,
                    double.infinity,
                  ),
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...head,
                      Expanded(child: body(children)),
                    ],
                  ),
                ),
              ),
            ),
          )
        // Tembel liste (ListView) yerine sütun: ekran okuyucu sırası
        // (amaç, içerik, Geri) yalnızca tek sütunda korunuyor.
        : SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.s2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...head, body(children)],
            ),
          );
    final bottom = pinned;
    return Scaffold(
      body: SafeArea(
        child: bottom == null
            ? content
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Ekran okuyucu: kaydırılan alanın tamamı (amaç, içerik,
                  // Geri), sonra sabit öğe.
                  Expanded(
                    child: Semantics(
                      sortKey: const OrdinalSortKey(1),
                      child: content,
                    ),
                  ),
                  Semantics(
                    sortKey: const OrdinalSortKey(2.5),
                    container: true,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.s2,
                        0,
                        AppSpace.s2,
                        AppSpace.s2,
                      ),
                      child: bottom,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Ekranın altına sabitlenen öğe: [SimplePage.pinned] ile aynı görünüm,
/// kendi düzenini kuran ekranlar (öğrenci ana ekranı) için.
class PinnedBottom extends StatelessWidget {
  final Widget child;

  const PinnedBottom({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpace.s2,
      0,
      AppSpace.s2,
      AppSpace.s2,
    ),
    child: child,
  );
}

/// Sol üstteki büyük "Geri" düğmesi (en az 64 x 64 dp).
class BigBackButton extends StatelessWidget {
  final VoidCallback onPressed;

  const BigBackButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return clampLargeText(
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.arrow_back, size: 28),
        label: const Text('Geri'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(120, simpleMinTarget),
          textStyle: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          side: BorderSide(color: theme.colorScheme.outline, width: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
        ),
      ),
    );
  }
}

enum BigButtonTone {
  /// Gradyan zemin, beyaz yazı (ana eylem).
  hero,

  /// Açık zemin, kalın kenarlık.
  outlined,

  /// Kırmızı zemin (Rotayı Bitir gibi).
  danger,
}

/// Öğrenci ekranlarının büyük düğmesi: ikon solda, yazı ortada, en az
/// 24 sp kalın yazı, en az 64 dp yükseklik. Ekran okuyucu yalnızca
/// [semanticsLabel]'ı (verilmezse yazıyı) okur.
class BigButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? semanticsLabel;

  /// Yazının altında küçük ikinci satır (ör. "Neredeyim?" sonucu).
  final String? detail;
  final BigButtonTone tone;

  /// Yazı stili (verilmezse 24 sp kalın).
  final TextStyle? labelStyle;

  /// İkon üstte, yazı altta: yan yana iki düğme gibi dar yerler için;
  /// yazı tüm genişliği kullanır, sözcük ortasından bölünmez.
  final bool vertical;

  const BigButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.semanticsLabel,
    this.detail,
    this.tone = BigButtonTone.outlined,
    this.labelStyle,
    this.vertical = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final design = AppDesign.of(context);
    final radius = BorderRadius.circular(AppRadius.card);
    final enabled = onPressed != null;
    // Büyük yazıda ikon yanında yer kalmaz, sözcükler ortadan bölünür:
    // ikon üste alınır.
    final stacked = vertical || MediaQuery.textScalerOf(context).scale(10) > 13;

    final (
      Color foreground,
      Color iconColor,
      BoxDecoration decoration,
    ) = switch (tone) {
      BigButtonTone.hero => (
        design.onHero,
        design.onHero,
        BoxDecoration(
          gradient: design.heroGradient,
          borderRadius: radius,
          boxShadow: design.cardShadow,
          border: design.heroBorder == BorderSide.none
              ? null
              : Border.fromBorderSide(design.heroBorder),
        ),
      ),
      BigButtonTone.outlined => (
        scheme.onSurface,
        scheme.primary,
        BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: radius,
          border: Border.all(color: scheme.outline, width: 2),
          boxShadow: design.cardShadow,
        ),
      ),
      BigButtonTone.danger => (
        scheme.onError,
        scheme.onError,
        BoxDecoration(color: scheme.error, borderRadius: radius),
      ),
    };

    final text = clampLargeText(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: (labelStyle ?? theme.textTheme.headlineSmall)?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: AppSpace.s1),
            Text(
              detail!,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel ?? [label, ?detail].join('. '),
      onTap: onPressed,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : 0.6,
        child: DecoratedBox(
          decoration: decoration,
          child: Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: simpleMinTarget,
                  minWidth: simpleMinTarget,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: stacked ? AppSpace.s1 : AppSpace.s2,
                    vertical: AppSpace.s2,
                  ),
                  child: stacked
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon, size: 36, color: iconColor),
                              const SizedBox(height: AppSpace.s1),
                              text,
                            ],
                          ),
                        )
                      : Row(
                          children: [
                            Icon(icon, size: 36, color: iconColor),
                            const SizedBox(width: AppSpace.s1),
                            Expanded(child: Center(child: text)),
                            // İkon kadar boşluk: yazı gerçekten ortada dursun.
                            const SizedBox(width: 36 + AppSpace.s1),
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

/// Dikey büyük düğme listesi; aralarında 12 dp boşluk. [fill] true ise
/// düğmeler kalan alanı eşit paylaşır.
class BigButtonColumn extends StatelessWidget {
  final List<Widget> buttons;
  final bool fill;

  const BigButtonColumn({super.key, required this.buttons, this.fill = false});

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < buttons.length; i++) {
      if (i > 0) items.add(const SizedBox(height: 12));
      items.add(fill ? Expanded(child: buttons[i]) : buttons[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
      children: items,
    );
  }
}

/// "Rotayı bitirmek istiyor musunuz?" gibi iki büyük düğmeli onay.
/// Evet seçilirse true döner.
Future<bool> confirmBig(
  BuildContext context, {
  required String question,
  required String yes,
  required String no,
  IconData yesIcon = Icons.check,
  IconData noIcon = Icons.close,
  bool yesIsDanger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.s2),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.s3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              namesRoute: true,
              child: Text(
                question,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: AppSpace.s3),
            BigButton(
              label: yes,
              icon: yesIcon,
              tone: yesIsDanger ? BigButtonTone.danger : BigButtonTone.hero,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 12),
            BigButton(
              label: no,
              icon: noIcon,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    ),
  );
  return result == true;
}
