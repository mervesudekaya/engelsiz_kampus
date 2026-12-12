import 'package:material_ui/material_ui.dart';

/// Engelsiz Kampüs tasarım sistemi.
///
/// Ekranlar renk, boşluk ve köşe değerlerini yalnızca buradan alır:
/// `Theme.of(context).colorScheme`, `AppDesign.of(context)`, [AppSpace]
/// ve [AppRadius]. Dört tema var: açık, koyu ve bunların yüksek kontrastlı
/// sürümleri. Yüksek kontrast ayarlardan ya da işletim sisteminin
/// "yüksek kontrastlı metin" ayarından otomatik açılır.
abstract final class AppColors {
  /// Açık tema zemini.
  static const background = Color(0xFFF8FAFC);

  /// Başlıklar ve koyu metin (koyu lacivert).
  static const navy = Color(0xFF14213D);

  /// Ana kart gradyanının başı (koyu turkuaz) ve sonu (mavi).
  static const turquoise = Color(0xFF0E7490);
  static const blue = Color(0xFF1D4ED8);

  /// Koyu tema zemini.
  static const darkBackground = Color(0xFF0B1324);

  /// Durum renkleri (rozetler); hepsi kendi zeminlerinde 4.5:1'i geçer.
  static const goodBackground = Color(0xFFDCFCE7);
  static const goodForeground = Color(0xFF14532D);
  static const offBackground = Color(0xFFFEE2E2);
  static const offForeground = Color(0xFF7F1D1D);
}

/// Boşluklar: 8'in katları.
abstract final class AppSpace {
  static const double s1 = 8;
  static const double s2 = 16;
  static const double s3 = 24;
  static const double s4 = 32;
  static const double s5 = 40;
  static const double s6 = 48;
}

abstract final class AppRadius {
  /// Kartlar.
  static const double card = 24;

  /// Butonlar ve arama kutusu.
  static const double control = 16;

  /// Rozetler (ör. "GPS Aktif").
  static const double badge = 999;
}

/// Temadan gelen tasarım değerleri (Material'in renk şemasında karşılığı
/// olmayanlar). `AppDesign.of(context)` ile okunur.
@immutable
class AppDesign extends ThemeExtension<AppDesign> {
  /// Ana kartların (Neredeyim?, Rota Oluştur, Yardım İste) zemini.
  final Gradient heroGradient;

  /// Ana kart üzerindeki yazı ve ikon rengi.
  final Color onHero;

  /// Yüksek kontrastta ana kartın kenarlığı; diğer temalarda yok.
  final BorderSide heroBorder;

  /// Ana karttaki ikinci buton: beyaz zemin, mavi yazı.
  final Color heroButtonBackground;
  final Color heroButtonForeground;

  /// Kart gölgesi (yüksek kontrastta gölge yok, kenarlık var).
  final List<BoxShadow> cardShadow;

  /// Rozet renkleri.
  final Color goodBadgeBackground;
  final Color goodBadgeForeground;
  final Color offBadgeBackground;
  final Color offBadgeForeground;

  /// Alt menüde seçili sekmenin rengi (ikon, yazı, gösterge çizgisi).
  final Color navSelected;

  /// Haritadaki rota çizgisinin renkleri (başlangıçtan hedefe gradyan).
  /// Harita karoları her temada açık renkli olduğu için koyu tonlar.
  final List<Color> routeLine;

  const AppDesign({
    required this.heroGradient,
    required this.onHero,
    required this.heroBorder,
    required this.heroButtonBackground,
    required this.heroButtonForeground,
    required this.cardShadow,
    required this.goodBadgeBackground,
    required this.goodBadgeForeground,
    required this.offBadgeBackground,
    required this.offBadgeForeground,
    required this.navSelected,
    required this.routeLine,
  });

  static AppDesign of(BuildContext context) =>
      Theme.of(context).extension<AppDesign>()!;

  /// Normal temalarda: koyu turkuazdan maviye gradyan, beyaz yazı.
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.turquoise, AppColors.blue],
  );

  static const _softShadow = [
    BoxShadow(
      color: Color(0x1A14213D), // %10 lacivert
      blurRadius: 24,
      offset: Offset(0, 8),
    ),
  ];

  static const light = AppDesign(
    heroGradient: brandGradient,
    onHero: Colors.white,
    heroBorder: BorderSide.none,
    heroButtonBackground: Colors.white,
    heroButtonForeground: AppColors.blue,
    cardShadow: _softShadow,
    goodBadgeBackground: AppColors.goodBackground,
    goodBadgeForeground: AppColors.goodForeground,
    offBadgeBackground: AppColors.offBackground,
    offBadgeForeground: AppColors.offForeground,
    navSelected: AppColors.turquoise,
    routeLine: [AppColors.turquoise, AppColors.blue],
  );

  static const dark = AppDesign(
    heroGradient: brandGradient,
    onHero: Colors.white,
    heroBorder: BorderSide.none,
    heroButtonBackground: Colors.white,
    heroButtonForeground: AppColors.blue,
    cardShadow: [
      BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 8)),
    ],
    goodBadgeBackground: Color(0xFF14532D),
    goodBadgeForeground: Color(0xFFDCFCE7),
    offBadgeBackground: Color(0xFF7F1D1D),
    offBadgeForeground: Color(0xFFFEE2E2),
    // Koyu zeminde okunur açık turkuaz.
    navSelected: Color(0xFF5EEAD4),
    routeLine: [AppColors.turquoise, AppColors.blue],
  );

  /// Yüksek kontrast (açık): gradyan yerine düz koyu mavi, siyah kenarlık.
  static const highContrastLight = AppDesign(
    heroGradient: LinearGradient(
      colors: [Color(0xFF0B2A80), Color(0xFF0B2A80)],
    ),
    onHero: Colors.white,
    heroBorder: BorderSide(color: Colors.black, width: 2),
    heroButtonBackground: Colors.white,
    heroButtonForeground: Color(0xFF0B2A80),
    cardShadow: [],
    goodBadgeBackground: Colors.white,
    goodBadgeForeground: Colors.black,
    offBadgeBackground: Colors.white,
    offBadgeForeground: Colors.black,
    navSelected: Color(0xFF0B2A80),
    routeLine: [Color(0xFF0B2A80), Color(0xFF0B2A80)],
  );

  /// Yüksek kontrast (koyu): siyah kart, beyaz kenarlık ve yazı.
  static const highContrastDark = AppDesign(
    heroGradient: LinearGradient(colors: [Colors.black, Colors.black]),
    onHero: Colors.white,
    heroBorder: BorderSide(color: Colors.white, width: 2),
    heroButtonBackground: Colors.white,
    heroButtonForeground: Colors.black,
    cardShadow: [],
    goodBadgeBackground: Colors.black,
    goodBadgeForeground: Colors.white,
    offBadgeBackground: Colors.black,
    offBadgeForeground: Colors.white,
    navSelected: Colors.white,
    routeLine: [Color(0xFF0B2A80), Color(0xFF0B2A80)],
  );

  @override
  AppDesign copyWith({
    Gradient? heroGradient,
    Color? onHero,
    BorderSide? heroBorder,
    Color? heroButtonBackground,
    Color? heroButtonForeground,
    List<BoxShadow>? cardShadow,
    Color? goodBadgeBackground,
    Color? goodBadgeForeground,
    Color? offBadgeBackground,
    Color? offBadgeForeground,
    Color? navSelected,
    List<Color>? routeLine,
  }) => AppDesign(
    heroGradient: heroGradient ?? this.heroGradient,
    onHero: onHero ?? this.onHero,
    heroBorder: heroBorder ?? this.heroBorder,
    heroButtonBackground: heroButtonBackground ?? this.heroButtonBackground,
    heroButtonForeground: heroButtonForeground ?? this.heroButtonForeground,
    cardShadow: cardShadow ?? this.cardShadow,
    goodBadgeBackground: goodBadgeBackground ?? this.goodBadgeBackground,
    goodBadgeForeground: goodBadgeForeground ?? this.goodBadgeForeground,
    offBadgeBackground: offBadgeBackground ?? this.offBadgeBackground,
    offBadgeForeground: offBadgeForeground ?? this.offBadgeForeground,
    navSelected: navSelected ?? this.navSelected,
    routeLine: routeLine ?? this.routeLine,
  );

  /// Tema geçişlerinde ara değer yok: renkler erişilebilirlik için
  /// doğrulanmış değerler arasında atlar.
  @override
  AppDesign lerp(AppDesign? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

abstract final class AppTheme {
  static ThemeData light() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.blue,
          brightness: Brightness.light,
        ).copyWith(
          primary: AppColors.blue,
          onPrimary: Colors.white,
          secondary: AppColors.turquoise,
          onSecondary: Colors.white,
          surface: AppColors.background,
          onSurface: AppColors.navy,
          onSurfaceVariant: const Color(0xFF334155),
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: Colors.white,
          surfaceContainer: const Color(0xFFF1F5F9),
          surfaceContainerHigh: const Color(0xFFE2E8F0),
          surfaceContainerHighest: const Color(0xFFE2E8F0),
          outline: const Color(0xFF64748B),
          outlineVariant: const Color(0xFFCBD5E1),
        );
    return _build(scheme, AppDesign.light, highContrast: false);
  }

  static ThemeData dark() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.blue,
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xFF93C5FD),
          onPrimary: AppColors.navy,
          secondary: const Color(0xFF67E8F9),
          onSecondary: AppColors.navy,
          surface: AppColors.darkBackground,
          onSurface: const Color(0xFFE8ECF5),
          onSurfaceVariant: const Color(0xFFC5CDDD),
          surfaceContainerLowest: const Color(0xFF070D1A),
          surfaceContainerLow: AppColors.navy,
          surfaceContainer: const Color(0xFF1A2846),
          surfaceContainerHigh: const Color(0xFF243556),
          surfaceContainerHighest: const Color(0xFF2B3D61),
        );
    return _build(scheme, AppDesign.dark, highContrast: false);
  }

  /// Beyaz zemin, siyah yazı, koyu mavi vurgu; kenarlıklar kalın ve siyah.
  static ThemeData highContrastLight() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.blue,
          brightness: Brightness.light,
        ).copyWith(
          primary: const Color(0xFF0B2A80),
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFF0B2A80),
          onPrimaryContainer: Colors.white,
          secondary: Colors.black,
          onSecondary: Colors.white,
          secondaryContainer: Colors.black,
          onSecondaryContainer: Colors.white,
          surface: Colors.white,
          onSurface: Colors.black,
          onSurfaceVariant: Colors.black,
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: Colors.white,
          surfaceContainer: Colors.white,
          surfaceContainerHigh: Colors.white,
          surfaceContainerHighest: Colors.white,
          outline: Colors.black,
          outlineVariant: Colors.black,
          error: const Color(0xFF8C0000),
          onError: Colors.white,
          inverseSurface: Colors.black,
          onInverseSurface: Colors.white,
        );
    return _build(scheme, AppDesign.highContrastLight, highContrast: true);
  }

  /// Siyah zemin, beyaz yazı, açık mavi vurgu; kenarlıklar kalın ve beyaz.
  static ThemeData highContrastDark() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.blue,
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xFFCFE0FF),
          onPrimary: Colors.black,
          primaryContainer: const Color(0xFFCFE0FF),
          onPrimaryContainer: Colors.black,
          secondary: Colors.white,
          onSecondary: Colors.black,
          secondaryContainer: Colors.white,
          onSecondaryContainer: Colors.black,
          surface: Colors.black,
          onSurface: Colors.white,
          onSurfaceVariant: Colors.white,
          surfaceContainerLowest: Colors.black,
          surfaceContainerLow: Colors.black,
          surfaceContainer: Colors.black,
          surfaceContainerHigh: Colors.black,
          surfaceContainerHighest: Colors.black,
          outline: Colors.white,
          outlineVariant: Colors.white,
          error: const Color(0xFFFFB4AB),
          onError: Colors.black,
          inverseSurface: Colors.white,
          onInverseSurface: Colors.black,
        );
    return _build(scheme, AppDesign.highContrastDark, highContrast: true);
  }

  static ThemeData _build(
    ColorScheme scheme,
    AppDesign design, {
    required bool highContrast,
  }) {
    final borderWidth = highContrast ? 2.0 : 1.0;
    // Normal temada kartlar gölgeyle ayrılır; yüksek kontrastta kalın
    // kenarlıkla.
    final cardBorder = highContrast
        ? BorderSide(color: scheme.outline, width: borderWidth)
        : BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6));
    // Büyük, kolay dokunulan butonlar (en az 48x48 dp; biz 56 yüksekliğe çıkıyoruz).
    const buttonMinSize = Size(64, 56);
    const buttonPadding = EdgeInsets.symmetric(
      horizontal: AppSpace.s3,
      vertical: AppSpace.s2,
    );
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.control),
    );

    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    // Düğme yazısı temanın yazı ailesini taşır (yalın TextStyle taşımaz).
    final buttonText = base.textTheme.labelLarge!.copyWith(
      fontSize: 17,
      fontWeight: FontWeight.w600,
    );
    // Başlıklar kalın ve (açık temada) koyu lacivert.
    final textTheme = base.textTheme
        .copyWith(
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        )
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

    return base.copyWith(
      textTheme: textTheme,
      extensions: [design],
      scaffoldBackgroundColor: scheme.surface,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        scrolledUnderElevation: highContrast ? 0 : 2,
        shape: highContrast
            ? Border(bottom: BorderSide(color: scheme.outline, width: 2))
            : null,
      ),
      cardTheme: CardThemeData(
        elevation: highContrast ? 0 : 1,
        shadowColor: AppColors.navy.withValues(alpha: 0.25),
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: cardBorder,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonMinSize,
          padding: buttonPadding,
          textStyle: buttonText,
          shape: controlShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonMinSize,
          padding: buttonPadding,
          textStyle: buttonText,
          shape: controlShape,
          side: BorderSide(color: scheme.outline, width: borderWidth),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          textStyle: buttonText,
          shape: controlShape,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      listTileTheme: const ListTileThemeData(
        minVerticalPadding: 12,
        contentPadding: EdgeInsets.symmetric(
          horizontal: AppSpace.s2,
          vertical: 4,
        ),
      ),
      // Anahtarın durumu yalnızca renkle değil, başparmaktaki ikonla da görünür.
      switchTheme: SwitchThemeData(
        thumbIcon: WidgetStateProperty.resolveWith(
          (states) => Icon(
            states.contains(WidgetState.selected) ? Icons.check : Icons.close,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(width: borderWidth),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: scheme.outline, width: borderWidth),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s2,
          vertical: AppSpace.s2,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: highContrast ? scheme.outline : scheme.outlineVariant,
        thickness: borderWidth,
      ),
    );
  }
}
