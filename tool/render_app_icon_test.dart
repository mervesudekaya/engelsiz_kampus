// Uygulama ikonunu logodan üretir:
//   flutter test tool/render_app_icon_test.dart
//   dart run flutter_launcher_icons
// Çıktı: assets/branding/app_icon.png (tam ikon, açık zemin) ve
// assets/branding/app_icon_foreground.png (Android uyarlanabilir ikon ön
// katmanı, saydam; güvenli alan için kenarlarda boşluk bırakılır).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:engelsiz_kampus/core/theme/app_theme.dart';
import 'package:engelsiz_kampus/core/widgets/app_logo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _render(
  String path, {
  required double logoFraction,
  Color? background,
}) async {
  const size = 1024.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  if (background != null) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, size, size),
      Paint()..color = background,
    );
  }
  final h = size * logoFraction;
  final w = h * logoAspectRatio;
  canvas.translate((size - w) / 2, (size - h) / 2);
  paintAppLogo(canvas, Size(w, h));
  final image = await recorder.endRecording().toImage(1024, 1024);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  test('uygulama ikonunu üret', () async {
    await _render(
      'assets/branding/app_icon.png',
      logoFraction: 0.72,
      background: AppColors.background,
    );
    await _render('assets/branding/app_icon_foreground.png', logoFraction: 0.5);
    expect(File('assets/branding/app_icon.png').existsSync(), isTrue);
  });
}
