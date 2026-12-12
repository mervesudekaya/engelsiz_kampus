import 'dart:math' as math;

import 'package:engelsiz_kampus/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// WCAG 2.x kontrast oranı.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Doğrusal gradyanın [t] (0..1) noktasındaki rengi.
Color colorAt(LinearGradient g, double t) {
  final colors = g.colors;
  final stops =
      g.stops ??
      [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)];
  if (t <= stops.first) return colors.first;
  for (var i = 1; i < colors.length; i++) {
    if (t <= stops[i]) {
      final span = stops[i] - stops[i - 1];
      final local = span == 0 ? 0.0 : (t - stops[i - 1]) / span;
      return Color.lerp(colors[i - 1], colors[i], local)!;
    }
  }
  return colors.last;
}

void main() {
  final themes = {
    'açık': AppTheme.light(),
    'yüksek kontrast açık': AppTheme.highContrastLight(),
  };

  for (final MapEntry(key: name, value: theme) in themes.entries) {
    group('$name tema', () {
      final design = theme.extension<AppDesign>()!;

      test('ana kartların (Neredeyim?, Rota Oluştur, Yardım İste) yazısı '
          'gradyanın her noktasında en az 4.5:1', () {
        final gradient = design.heroGradient as LinearGradient;
        var worst = double.infinity;
        for (var i = 0; i <= 100; i++) {
          final c = contrast(design.onHero, colorAt(gradient, i / 100));
          worst = math.min(worst, c);
        }
        expect(worst, greaterThanOrEqualTo(4.5), reason: 'en kötü: $worst');
      });

      test('ana karttaki beyaz buton yazısı en az 4.5:1', () {
        expect(
          contrast(design.heroButtonForeground, design.heroButtonBackground),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('yönetici üst çubuğu: yazı vurgu rengine karşı en az 4.5:1', () {
        expect(
          contrast(design.onStaffAccent, design.staffAccent),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('GPS rozetleri en az 4.5:1', () {
        expect(
          contrast(design.goodBadgeForeground, design.goodBadgeBackground),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(design.offBadgeForeground, design.offBadgeBackground),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('alt menü: seçili ve seçili olmayan sekme en az 4.5:1', () {
        final s = theme.colorScheme;
        expect(
          contrast(design.navSelected, s.surfaceContainerLow),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(s.onSurfaceVariant, s.surfaceContainerLow),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('nötr rozet ve gizlilik notu kutusu en az 4.5:1', () {
        final s = theme.colorScheme;
        expect(
          contrast(s.onSurface, s.surfaceContainerHighest),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('Rota Oluştur kartındaki beyaz daire içindeki ikon en az 3:1', () {
        // İkon (grafik öğe) için WCAG 1.4.11: 3:1.
        expect(
          contrast(design.heroButtonForeground, design.heroButtonBackground),
          greaterThanOrEqualTo(3),
        );
      });

      test('öğrenci düğmeleri: açık düğme ve "Rotayı Bitir" yazısı en az '
          '4.5:1, ikon ve kenarlık en az 3:1', () {
        final s = theme.colorScheme;
        expect(
          contrast(s.onSurface, s.surfaceContainerLow),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(s.primary, s.surfaceContainerLow),
          greaterThanOrEqualTo(3),
        );
        expect(
          contrast(s.outline, s.surfaceContainerLow),
          greaterThanOrEqualTo(3),
        );
        expect(contrast(s.onError, s.error), greaterThanOrEqualTo(4.5));
      });

      test('başlık ve gövde yazısı zemine karşı en az 4.5:1', () {
        final s = theme.colorScheme;
        expect(contrast(s.onSurface, s.surface), greaterThanOrEqualTo(4.5));
        expect(
          contrast(s.onSurfaceVariant, s.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(contrast(s.onPrimary, s.primary), greaterThanOrEqualTo(4.5));
      });
    });
  }

  test('yüksek kontrastta gradyan yok: düz koyu renk', () {
    final colors =
        (AppTheme.highContrastLight().extension<AppDesign>()!.heroGradient
                as LinearGradient)
            .colors;
    expect(colors.toSet(), hasLength(1));
    expect(colors.first.computeLuminance(), lessThan(0.05));
  });

  test('her iki tema da açık zeminli (koyu tema yok)', () {
    for (final theme in [AppTheme.light(), AppTheme.highContrastLight()]) {
      expect(theme.brightness, Brightness.light);
      expect(
        theme.scaffoldBackgroundColor.computeLuminance(),
        greaterThan(0.9),
      );
    }
  });

  test('yönetici vurgusu açık temada koyu lacivert', () {
    expect(AppDesign.light.staffAccent, AppColors.navy);
  });

  test('açık temada tasarım renkleri: zemin F8FAFC, başlık lacivert', () {
    final theme = AppTheme.light();
    expect(theme.scaffoldBackgroundColor, AppColors.background);
    expect(theme.colorScheme.onSurface, AppColors.navy);
    expect((AppDesign.light.heroGradient as LinearGradient).colors, [
      AppColors.turquoise,
      AppColors.blue,
    ]);
  });
}
