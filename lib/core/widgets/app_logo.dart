import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Logonun en/boy oranı (genişlik / yükseklik).
const logoAspectRatio = 100 / 120;

/// Engelsiz Kampüs logosu: turkuaz-mavi altıgen konum işareti.
///
/// Altıgenin alt köşesi uzayarak işaretin ucunu oluşturur; ortada altıgen
/// bir boşluk vardır. Aynı çizim uygulama ikonunu üretmek için de
/// kullanılır (tool/render_app_icon.dart).
void paintAppLogo(Canvas canvas, Size size) {
  // Çizim 100 x 120'lik bir kutuya göre tasarlandı; ölçeklenir.
  final s = size.height / 120;
  final dx = (size.width - 100 * s) / 2;
  Offset p(double x, double y) => Offset(dx + x * s, y * s);

  final outer = Path()
    ..moveTo(p(50, 4).dx, p(50, 4).dy)
    ..lineTo(p(88, 26).dx, p(88, 26).dy)
    ..lineTo(p(88, 66).dx, p(88, 66).dy)
    ..lineTo(p(50, 116).dx, p(50, 116).dy)
    ..lineTo(p(12, 66).dx, p(12, 66).dy)
    ..lineTo(p(12, 26).dx, p(12, 26).dy)
    ..close();

  // Ortadaki altıgen boşluk (merkez 50,46; yarıçap 17).
  final hole = Path()
    ..moveTo(p(50, 29).dx, p(50, 29).dy)
    ..lineTo(p(64.7, 37.5).dx, p(64.7, 37.5).dy)
    ..lineTo(p(64.7, 54.5).dx, p(64.7, 54.5).dy)
    ..lineTo(p(50, 63).dx, p(50, 63).dy)
    ..lineTo(p(35.3, 54.5).dx, p(35.3, 54.5).dy)
    ..lineTo(p(35.3, 37.5).dx, p(35.3, 37.5).dy)
    ..close();

  final shape = Path.combine(PathOperation.difference, outer, hole);
  final bounds = outer.getBounds();
  canvas.drawPath(
    shape,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF14B8A6), AppColors.turquoise, AppColors.blue],
        stops: [0, 0.45, 1],
      ).createShader(bounds),
  );

  // Mücevher gibi yüzeyler: sol yarı biraz açık, alt sağ biraz koyu.
  final leftFacet = Path()
    ..moveTo(p(50, 4).dx, p(50, 4).dy)
    ..lineTo(p(50, 29).dx, p(50, 29).dy)
    ..lineTo(p(35.3, 37.5).dx, p(35.3, 37.5).dy)
    ..lineTo(p(35.3, 54.5).dx, p(35.3, 54.5).dy)
    ..lineTo(p(50, 63).dx, p(50, 63).dy)
    ..lineTo(p(50, 116).dx, p(50, 116).dy)
    ..lineTo(p(12, 66).dx, p(12, 66).dy)
    ..lineTo(p(12, 26).dx, p(12, 26).dy)
    ..close();
  canvas.drawPath(
    leftFacet,
    Paint()..color = Colors.white.withValues(alpha: 0.14),
  );
  final lowerRightFacet = Path()
    ..moveTo(p(64.7, 54.5).dx, p(64.7, 54.5).dy)
    ..lineTo(p(88, 66).dx, p(88, 66).dy)
    ..lineTo(p(50, 116).dx, p(50, 116).dy)
    ..lineTo(p(50, 63).dx, p(50, 63).dy)
    ..close();
  canvas.drawPath(
    lowerRightFacet,
    Paint()..color = AppColors.navy.withValues(alpha: 0.18),
  );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  @override
  void paint(Canvas canvas, Size size) => paintAppLogo(canvas, size);

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Logo. Varsayılan olarak ekran okuyucudan gizlidir (yanındaki uygulama
/// adı okunur); tek başına kullanılıyorsa [semanticLabel] verin.
class AppLogo extends StatelessWidget {
  final double height;
  final String? semanticLabel;

  const AppLogo({super.key, this.height = 48, this.semanticLabel});

  @override
  Widget build(BuildContext context) {
    final logo = CustomPaint(
      size: Size(height * logoAspectRatio, height),
      painter: const _LogoPainter(),
    );
    return semanticLabel == null
        ? ExcludeSemantics(child: logo)
        : Semantics(image: true, label: semanticLabel, child: logo);
  }
}
