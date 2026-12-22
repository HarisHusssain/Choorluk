import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class ChoorlukColors {
  const ChoorlukColors._();

  // Brand & Accent Tokens
  static const Color brandCrimson = Color(0xFFD91430);
  static const Color brandBurgundy = Color(0xFF7A101C);
  static const Color brandEspresso = Color(0xFF1C1714);
  static const Color brandAlabaster = Color(0xFFFAF8F5);
  static const Color accentGold = Color(0xFFE5A93C);
  static const Color success = Color(0xFF4D6B3C);
  static const Color successTint = Color(0xFF84B357);

  // Light Mode Palette
  static const Color lightPrimary = Color(0xFFAE0021);
  static const Color lightOnPrimary = Color(0xFFFFFFFF);
  static const Color lightPrimaryContainer = Color(0xFFD91430);
  static const Color lightOnPrimaryContainer = Color(0xFFFFEDEC);
  static const Color lightSecondary = Color(0xFFA93438);
  static const Color lightOnSecondary = Color(0xFFFFFFFF);
  static const Color lightSecondaryContainer = Color(0xFFFD7271);
  static const Color lightOnSecondaryContainer = Color(0xFF6F0514);
  static const Color lightTertiary = Color(0xFF005E73);
  static const Color lightOnTertiary = Color(0xFFFFFFFF);
  static const Color lightError = Color(0xFFBA1A1A);
  static const Color lightOnError = Color(0xFFFFFFFF);
  static const Color lightBackground = Color(0xFFFFF8F7);
  static const Color lightOnBackground = Color(0xFF281716);
  static const Color lightSurface = Color(0xFFFFF8F7);
  static const Color lightSurfaceDim = Color(0xFFF3D3D1);
  static const Color lightSurfaceBright = Color(0xFFFFF8F7);
  static const Color lightSurfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color lightSurfaceContainerLow = Color(0xFFFFF0EF);
  static const Color lightSurfaceContainer = Color(0xFFFFE9E7);
  static const Color lightSurfaceContainerHigh = Color(0xFFFFE1E0);
  static const Color lightSurfaceContainerHighest = Color(0xFFFCDBD9);
  static const Color lightOnSurface = Color(0xFF281716);
  static const Color lightSurfaceVariant = Color(0xFFFFDAD8);
  static const Color lightOnSurfaceVariant = Color(0xFF5D3F3E);
  static const Color lightOutline = Color(0xFF916F6D);
  static const Color lightOutlineVariant = Color(0xFFE6BDBB);
  static const Color lightInverseSurface = Color(0xFF3F2B2A);
  static const Color lightInverseOnSurface = Color(0xFFFFEDEB);
  static const Color lightInversePrimary = Color(0xFFFFB3B0);

  // Dark Mode Palette
  static const Color darkPrimary = Color(0xFFFFB3B0);
  static const Color darkOnPrimary = Color(0xFF680010);
  static const Color darkPrimaryContainer = Color(0xFFD91430);
  static const Color darkOnPrimaryContainer = Color(0xFFFFEDEC);
  static const Color darkSecondary = Color(0xFFFFB3B0);
  static const Color darkOnSecondary = Color(0xFF680010);
  static const Color darkSecondaryContainer = Color(0xFF8C1E25);
  static const Color darkOnSecondaryContainer = Color(0xFFFF9E9B);
  static const Color darkTertiary = Color(0xFF7CD2EF);
  static const Color darkOnTertiary = Color(0xFF003543);
  static const Color darkError = Color(0xFFFFB4AB);
  static const Color darkOnError = Color(0xFF690005);
  static const Color darkBackground = Color(0xFF1F0F0E);
  static const Color darkOnBackground = Color(0xFFFCDBD9);
  static const Color darkSurface = Color(0xFF1F0F0E);
  static const Color darkSurfaceDim = Color(0xFF1F0F0E);
  static const Color darkSurfaceBright = Color(0xFF493433);
  static const Color darkSurfaceContainerLowest = Color(0xFF190A09);
  static const Color darkSurfaceContainerLow = Color(0xFF281716);
  static const Color darkSurfaceContainer = Color(0xFF2D1B1A);
  static const Color darkSurfaceContainerHigh = Color(0xFF382524);
  static const Color darkSurfaceContainerHighest = Color(0xFF44302F);
  static const Color darkOnSurface = Color(0xFFFCDBD9);
  static const Color darkSurfaceVariant = Color(0xFF5D3F3E);
  static const Color darkOnSurfaceVariant = Color(0xFFE6BDBB);
  static const Color darkOutline = Color(0xFFAD8886);
  static const Color darkOutlineVariant = Color(0xFF5D3F3E);
  static const Color darkInverseSurface = Color(0xFFFCDBD9);
  static const Color darkInverseOnSurface = Color(0xFF3F2B2A);
  static const Color darkInversePrimary = Color(0xFFBF0025);
}

class ChoorlukSpacing {
  const ChoorlukSpacing._();

  static const double gutterXs = 4;
  static const double gutterSm = 8;
  static const double gutterMd = 16;
  static const double gutterLg = 24;
  static const double gutterXl = 32;
  static const double section = 48;
  static const double pageMargin = 16;
  static const double gridGutter = 12;
  static const double maxContainerWidth = 1200;
}

class ChoorlukRadius {
  const ChoorlukRadius._();

  static const double sm = 4;
  static const double regular = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double full = 9999;

  static final BorderRadius cardBorderRadius = BorderRadius.circular(lg);
  static final BorderRadius inputBorderRadius = BorderRadius.circular(md);
  static final BorderRadius badgeBorderRadius = BorderRadius.circular(regular);
  static final BorderRadius pillBorderRadius = BorderRadius.circular(full);
}

class ChoorlukMotion {
  const ChoorlukMotion._();

  static const Duration stateChangeDuration = Duration(milliseconds: 120);
  static const Curve stateChangeCurve = Curves.easeOut;

  static const Duration surfaceEnterDuration = Duration(milliseconds: 240);
  static const Curve surfaceEnterCurve = Cubic(0.2, 0.0, 0.0, 1.0);

  static const Duration surfaceExitDuration = Duration(milliseconds: 160);
  static const Curve surfaceExitCurve = Cubic(0.3, 0.0, 1.0, 1.0);
}

class ChoorlukShadows {
  const ChoorlukShadows._();

  static const List<BoxShadow> floatingBar = [
    BoxShadow(
      color: Color(0x381C1714),
      blurRadius: 25,
      spreadRadius: -5,
      offset: Offset(0, 10),
    ),
  ];
}

class ChoorlukTypography {
  const ChoorlukTypography._();

  static TextStyle displayLg({Color? color}) => GoogleFonts.redHatDisplay(
    fontSize: 44,
    fontWeight: FontWeight.w800,
    height: 48 / 44,
    letterSpacing: -0.75,
    color: color,
  );

  static TextStyle displayLgMobile({Color? color}) => GoogleFonts.redHatDisplay(
    fontSize: 32,
    fontWeight: FontWeight.w800,
    height: 36 / 32,
    letterSpacing: -0.5,
    color: color,
  );

  static TextStyle headlineLg({Color? color}) => GoogleFonts.redHatDisplay(
    fontSize: 32,
    fontWeight: FontWeight.w800,
    height: 38 / 32,
    letterSpacing: -0.5,
    color: color,
  );

  static TextStyle headlineMd({Color? color}) => GoogleFonts.redHatDisplay(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 30 / 24,
    letterSpacing: -0.25,
    color: color,
  );

  static TextStyle headlineSm({Color? color}) => GoogleFonts.redHatDisplay(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 26 / 20,
    letterSpacing: -0.15,
    color: color,
  );

  static TextStyle titleLg({Color? color}) => GoogleFonts.commissioner(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    height: 24 / 18,
    letterSpacing: 0,
    color: color,
  );

  static TextStyle titleMd({Color? color}) => GoogleFonts.commissioner(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 22 / 16,
    letterSpacing: 0,
    color: color,
  );

  static TextStyle bodyLg({Color? color}) => GoogleFonts.commissioner(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 24 / 16,
    letterSpacing: 0,
    color: color,
  );

  static TextStyle bodyMd({Color? color}) => GoogleFonts.commissioner(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 20 / 14,
    letterSpacing: 0,
    color: color,
  );

  static TextStyle bodySm({Color? color}) => GoogleFonts.commissioner(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 18 / 12,
    letterSpacing: 0.1,
    color: color,
  );

  static TextStyle labelLg({Color? color}) => GoogleFonts.commissioner(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 20 / 14,
    letterSpacing: 0.1,
    color: color,
  );

  static TextStyle labelMd({Color? color}) => GoogleFonts.commissioner(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    height: 16 / 12,
    letterSpacing: 0.6,
    color: color,
  );

  static TextStyle labelSm({Color? color}) => GoogleFonts.commissioner(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 14 / 11,
    letterSpacing: 0.5,
    color: color,
  );

  static TextStyle monoMd({Color? color}) => GoogleFonts.splineSansMono(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 18 / 13,
    letterSpacing: 0.4,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: color,
  );

  static TextTheme buildTextTheme(Color primaryText, Color secondaryText) {
    return TextTheme(
      displayLarge: displayLgMobile(color: primaryText),
      headlineLarge: headlineLg(color: primaryText),
      headlineMedium: headlineMd(color: primaryText),
      headlineSmall: headlineSm(color: primaryText),
      titleLarge: titleLg(color: primaryText),
      titleMedium: titleMd(color: primaryText),
      bodyLarge: bodyLg(color: primaryText),
      bodyMedium: bodyMd(color: secondaryText),
      bodySmall: bodySm(color: secondaryText),
      labelLarge: labelLg(color: primaryText),
      labelMedium: labelMd(color: secondaryText),
      labelSmall: labelSm(color: secondaryText),
    );
  }
}

class ChoorlukTheme {
  const ChoorlukTheme._();

  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: ChoorlukColors.lightPrimary,
    onPrimary: ChoorlukColors.lightOnPrimary,
    primaryContainer: ChoorlukColors.lightPrimaryContainer,
    onPrimaryContainer: ChoorlukColors.lightOnPrimaryContainer,
    secondary: ChoorlukColors.lightSecondary,
    onSecondary: ChoorlukColors.lightOnSecondary,
    secondaryContainer: ChoorlukColors.lightSecondaryContainer,
    onSecondaryContainer: ChoorlukColors.lightOnSecondaryContainer,
    tertiary: ChoorlukColors.lightTertiary,
    onTertiary: ChoorlukColors.lightOnTertiary,
    error: ChoorlukColors.lightError,
    onError: ChoorlukColors.lightOnError,
    surface: ChoorlukColors.lightSurface,
    onSurface: ChoorlukColors.lightOnSurface,
    surfaceDim: ChoorlukColors.lightSurfaceDim,
    surfaceBright: ChoorlukColors.lightSurfaceBright,
    surfaceContainerLowest: ChoorlukColors.lightSurfaceContainerLowest,
    surfaceContainerLow: ChoorlukColors.lightSurfaceContainerLow,
    surfaceContainer: ChoorlukColors.lightSurfaceContainer,
    surfaceContainerHigh: ChoorlukColors.lightSurfaceContainerHigh,
    surfaceContainerHighest: ChoorlukColors.lightSurfaceContainerHighest,
    onSurfaceVariant: ChoorlukColors.lightOnSurfaceVariant,
    outline: ChoorlukColors.lightOutline,
    outlineVariant: ChoorlukColors.lightOutlineVariant,
    inverseSurface: ChoorlukColors.lightInverseSurface,
    onInverseSurface: ChoorlukColors.lightInverseOnSurface,
    inversePrimary: ChoorlukColors.lightInversePrimary,
  );

  static const ColorScheme darkColorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: ChoorlukColors.darkPrimary,
    onPrimary: ChoorlukColors.darkOnPrimary,
    primaryContainer: ChoorlukColors.darkPrimaryContainer,
    onPrimaryContainer: ChoorlukColors.darkOnPrimaryContainer,
    secondary: ChoorlukColors.darkSecondary,
    onSecondary: ChoorlukColors.darkOnSecondary,
    secondaryContainer: ChoorlukColors.darkSecondaryContainer,
    onSecondaryContainer: ChoorlukColors.darkOnSecondaryContainer,
    tertiary: ChoorlukColors.darkTertiary,
    onTertiary: ChoorlukColors.darkOnTertiary,
    error: ChoorlukColors.darkError,
    onError: ChoorlukColors.darkOnError,
    surface: ChoorlukColors.darkSurface,
    onSurface: ChoorlukColors.darkOnSurface,
    surfaceDim: ChoorlukColors.darkSurfaceDim,
    surfaceBright: ChoorlukColors.darkSurfaceBright,
    surfaceContainerLowest: ChoorlukColors.darkSurfaceContainerLowest,
    surfaceContainerLow: ChoorlukColors.darkSurfaceContainerLow,
    surfaceContainer: ChoorlukColors.darkSurfaceContainer,
    surfaceContainerHigh: ChoorlukColors.darkSurfaceContainerHigh,
    surfaceContainerHighest: ChoorlukColors.darkSurfaceContainerHighest,
    onSurfaceVariant: ChoorlukColors.darkOnSurfaceVariant,
    outline: ChoorlukColors.darkOutline,
    outlineVariant: ChoorlukColors.darkOutlineVariant,
    inverseSurface: ChoorlukColors.darkInverseSurface,
    onInverseSurface: ChoorlukColors.darkInverseOnSurface,
    inversePrimary: ChoorlukColors.darkInversePrimary,
  );

  static ThemeData light() {
    final textTheme = ChoorlukTypography.buildTextTheme(
      ChoorlukColors.lightOnBackground,
      ChoorlukColors.lightOnSurfaceVariant,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: lightColorScheme,
      scaffoldBackgroundColor: ChoorlukColors.brandAlabaster,
      textTheme: textTheme,
      dividerTheme: const DividerThemeData(
        color: ChoorlukColors.lightOutlineVariant,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: ChoorlukColors.brandAlabaster,
        foregroundColor: ChoorlukColors.lightOnBackground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: ChoorlukTypography.headlineSm(
          color: ChoorlukColors.lightOnBackground,
        ),
        shape: const Border(
          bottom: BorderSide(
            color: ChoorlukColors.lightOutlineVariant,
            width: 1,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: ChoorlukColors.lightSurfaceContainerLowest,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: ChoorlukRadius.cardBorderRadius,
          side: const BorderSide(
            color: ChoorlukColors.lightOutlineVariant,
            width: 1,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ChoorlukColors.brandCrimson,
          foregroundColor: ChoorlukColors.lightOnPrimary,
          disabledBackgroundColor: ChoorlukColors.lightSurfaceDim,
          disabledForegroundColor: ChoorlukColors.lightOnSurfaceVariant,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: ChoorlukSpacing.gutterLg,
            vertical: 14,
          ),
          textStyle: ChoorlukTypography.labelLg(
            color: ChoorlukColors.lightOnPrimary,
          ),
          shape: const StadiumBorder(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ChoorlukColors.lightOnBackground,
          side: const BorderSide(
            color: ChoorlukColors.lightOutlineVariant,
            width: 1,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: ChoorlukSpacing.gutterMd,
            vertical: 12,
          ),
          textStyle: ChoorlukTypography.labelLg(
            color: ChoorlukColors.lightOnBackground,
          ),
          shape: const StadiumBorder(),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: ChoorlukColors.lightSurfaceContainerLowest,
        selectedColor: ChoorlukColors.brandEspresso,
        labelStyle: ChoorlukTypography.labelLg(
          color: ChoorlukColors.lightOnBackground,
        ),
        secondaryLabelStyle: ChoorlukTypography.labelLg(
          color: ChoorlukColors.lightOnPrimary,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        shape: const StadiumBorder(
          side: BorderSide(
            color: ChoorlukColors.lightOutlineVariant,
            width: 1,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ChoorlukColors.lightSurfaceContainerLowest,
        hintStyle: ChoorlukTypography.bodyMd(
          color: ChoorlukColors.lightOnSurfaceVariant,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: ChoorlukSpacing.gutterMd,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: ChoorlukRadius.inputBorderRadius,
          borderSide: const BorderSide(
            color: ChoorlukColors.lightOutlineVariant,
            width: 1,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: ChoorlukRadius.inputBorderRadius,
          borderSide: const BorderSide(
            color: ChoorlukColors.lightOutlineVariant,
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: ChoorlukRadius.inputBorderRadius,
          borderSide: const BorderSide(
            color: ChoorlukColors.brandCrimson,
            width: 1.5,
          ),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: ChoorlukColors.brandCrimson,
        selectionColor: ChoorlukColors.brandCrimson.withValues(alpha: 0.2),
        selectionHandleColor: ChoorlukColors.brandCrimson,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ChoorlukColors.brandEspresso,
        contentTextStyle: ChoorlukTypography.labelLg(
          color: ChoorlukColors.lightOnPrimary,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: ChoorlukRadius.cardBorderRadius,
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: ChoorlukColors.brandAlabaster,
        dialHandColor: ChoorlukColors.brandCrimson,
        dialBackgroundColor: ChoorlukColors.lightSurfaceContainerLowest,
        hourMinuteColor: ChoorlukColors.brandCrimson.withValues(alpha: 0.12),
        hourMinuteTextColor: ChoorlukColors.brandEspresso,
        dayPeriodColor: ChoorlukColors.brandCrimson.withValues(alpha: 0.15),
        dayPeriodTextColor: ChoorlukColors.brandEspresso,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ChoorlukRadius.xl),
        ),
      ),
    );
  }

  static ThemeData dark() {
    final textTheme = ChoorlukTypography.buildTextTheme(
      ChoorlukColors.darkOnBackground,
      ChoorlukColors.darkOnSurfaceVariant,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: darkColorScheme,
      scaffoldBackgroundColor: ChoorlukColors.darkBackground,
      textTheme: textTheme,
      dividerTheme: const DividerThemeData(
        color: ChoorlukColors.darkOutlineVariant,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: ChoorlukColors.darkSurfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: ChoorlukRadius.cardBorderRadius,
          side: const BorderSide(
            color: ChoorlukColors.darkOutlineVariant,
            width: 1,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ChoorlukColors.brandCrimson,
          foregroundColor: ChoorlukColors.lightOnPrimary,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: ChoorlukSpacing.gutterLg,
            vertical: 14,
          ),
          textStyle: ChoorlukTypography.labelLg(
            color: ChoorlukColors.lightOnPrimary,
          ),
          shape: const StadiumBorder(),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ChoorlukColors.brandEspresso,
        contentTextStyle: ChoorlukTypography.labelLg(
          color: ChoorlukColors.lightOnPrimary,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: ChoorlukRadius.cardBorderRadius,
        ),
      ),
    );
  }

  /// Currency helper matching the Choorluk copy rule: "Rs 700", "Rs 1,100"
  static String formatPrice(num price) {
    final intVal = price.round();
    final formatted = intVal.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
    );
    return 'Rs $formatted';
  }
}
