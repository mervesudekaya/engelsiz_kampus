import 'package:material_ui/material_ui.dart';

/// Her ekranın üstünde duran "Demo Modu" etiketi. Uygulama uydurma
/// verilerle çalıştığı sürece kaldırılmamalı.
class DemoModeBanner extends StatelessWidget {
  const DemoModeBanner({super.key});

  /// Kısa tutulur: şerit her ekranda durur, ekran okuyucu her seferinde
  /// uzun bir uyarı okumasın.
  static const semanticsText = 'Demo modu';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Çok büyük yazıda etiket ekranın yarısını kaplayıp asıl içeriği
    // sıkıştırmasın: etiketin yazısı en fazla 1,5 kat büyür. Ekran okuyucu
    // yine tam açıklamayı (semanticsText) okur.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: _banner(context, scheme),
    );
  }

  Widget _banner(BuildContext context, ColorScheme scheme) {
    return Semantics(
      container: true,
      label: semanticsText,
      child: ExcludeSemantics(
        child: Material(
          color: scheme.inverseSurface,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.science_outlined,
                    size: 20,
                    color: scheme.onInverseSurface,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Demo modu · Gerçek veri değil',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: scheme.onInverseSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
