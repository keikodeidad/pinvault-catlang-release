import 'package:material_ui/material_ui.dart';

class PinColors {
  static const accent = Color(0xFFFF4D6D);
  static const accentDeep = Color(0xFFE01E4F);
  static const violet = Color(0xFFB983FF);
  static const mint = Color(0xFF6FE7C4);
  static const amber = Color(0xFFFFC46B);
  static const darkBg = Color(0xFF0C0910);
  static const darkSurface = Color(0xFF17111D);
  static const darkSurfaceAlt = Color(0xFF21182A);
  static const darkText = Color(0xFFF8F3FA);
  static const darkMuted = Color(0xFFA99BB5);
  static const darkOutline = Color(0xFF3A2D46);
}

class PinGradients {
  static const hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3A1030), Color(0xFF24113A), Color(0xFF12101F)],
  );

  static const heroLight = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFDCE7), Color(0xFFFFEFF5), Color(0xFFFFF7FA)],
  );

  static const accent = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFFF5C7A), Color(0xFFFF2E63), Color(0xFFC81E5B)],
  );

  static const violet = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFB983FF), Color(0xFF7A4DCC)],
  );

  static const mint = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF6FE7C4), Color(0xFF2FB89A)],
  );

  static const amber = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFC46B), Color(0xFFF08B3C)],
  );

  static const networkPinterest = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE60023), Color(0xFF8C0B22)],
  );

  static const networkTikTok = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF25F4EE), Color(0xFF101014), Color(0xFFFF0050)],
  );

  static const networkX = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3A3A3A), Color(0xFF0A0A0A)],
  );

  static const networkYoutube = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF4444), Color(0xFF8C0B0B)],
  );
}

class PinvaultTheme {
  static ThemeData dark() => _build(
        brightness: Brightness.dark,
        background: PinColors.darkBg,
        surface: PinColors.darkSurface,
        surfaceAlt: PinColors.darkSurfaceAlt,
        text: PinColors.darkText,
        muted: PinColors.darkMuted,
        outline: PinColors.darkOutline,
        primary: PinColors.accent,
        secondary: PinColors.violet,
        tertiary: PinColors.mint,
      );

  static ThemeData light() => _build(
        brightness: Brightness.light,
        background: const Color(0xFFFFF7FA),
        surface: Colors.white,
        surfaceAlt: const Color(0xFFFFEEF4),
        text: const Color(0xFF21121A),
        muted: const Color(0xFF7A687F),
        outline: const Color(0xFFE7D6DF),
        primary: const Color(0xFFD81B4A),
        secondary: const Color(0xFF6C3FC5),
        tertiary: const Color(0xFF00856F),
      );

  static ThemeData _build({
    required Brightness brightness,
    required Color background,
    required Color surface,
    required Color surfaceAlt,
    required Color text,
    required Color muted,
    required Color outline,
    required Color primary,
    required Color secondary,
    required Color tertiary,
  }) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: primary.withValues(alpha: dark ? 0.18 : 0.12),
      onPrimaryContainer: dark ? const Color(0xFFFFD9E1) : const Color(0xFF66001C),
      secondary: secondary,
      onSecondary: Colors.white,
      secondaryContainer: secondary.withValues(alpha: 0.18),
      onSecondaryContainer: dark ? const Color(0xFFEADBFF) : const Color(0xFF2A0A5E),
      tertiary: tertiary,
      onTertiary: const Color(0xFF00201A),
      tertiaryContainer: tertiary.withValues(alpha: 0.18),
      onTertiaryContainer: dark ? const Color(0xFFB9FFEB) : const Color(0xFF00382D),
      error: const Color(0xFFFF6B6B),
      onError: Colors.white,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: muted,
      outline: outline,
      outlineVariant: outline.withValues(alpha: 0.55),
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: text,
      onInverseSurface: background,
      inversePrimary: primary,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      splashFactory: InkSparkle.splashFactory,
    );

    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        displaySmall: TextStyle(
          fontSize: 34,
          height: 1.08,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.2,
          color: text,
        ),
        headlineMedium: TextStyle(
          fontSize: 26,
          height: 1.12,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.7,
          color: text,
        ),
        headlineSmall: TextStyle(
          fontSize: 22,
          height: 1.15,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: text,
        ),
        titleLarge: TextStyle(
          fontSize: 19,
          height: 1.2,
          fontWeight: FontWeight.w700,
          color: text,
        ),
        titleMedium: TextStyle(
          fontSize: 15.5,
          height: 1.25,
          fontWeight: FontWeight.w600,
          color: text,
        ),
        bodyLarge: TextStyle(fontSize: 16, height: 1.45, color: text),
        bodyMedium: TextStyle(fontSize: 14, height: 1.45, color: text),
        bodySmall: TextStyle(fontSize: 12.5, height: 1.4, color: muted),
        labelLarge: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: text,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
          color: muted,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: text,
        ),
        iconTheme: IconThemeData(color: text),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: outline.withValues(alpha: dark ? 0.5 : 0.8)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceAlt,
        hintStyle: TextStyle(color: muted, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: outline.withValues(alpha: 0.55)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: primary, width: 1.4),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          minimumSize: const Size(48, 50),
          side: BorderSide(color: outline),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        backgroundColor: dark ? const Color(0xFF100B15) : Colors.white,
        indicatorColor: primary.withValues(alpha: 0.16),
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? primary : muted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 23,
            color: selected ? primary : muted,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceAlt,
        selectedColor: primary.withValues(alpha: 0.2),
        side: BorderSide(color: outline.withValues(alpha: 0.6)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: TextStyle(fontSize: 12, color: text, fontWeight: FontWeight.w600),
        secondaryLabelStyle: TextStyle(fontSize: 12, color: primary, fontWeight: FontWeight.w700),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected) ? Colors.white : muted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? primary
              : outline.withValues(alpha: 0.4);
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primary,
        inactiveTrackColor: outline.withValues(alpha: 0.4),
        thumbColor: primary,
        overlayColor: primary.withValues(alpha: 0.16),
        trackHeight: 5,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? const Color(0xFF2A2033) : const Color(0xFF2B1622),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13.5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 8,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: outline.withValues(alpha: 0.35),
        circularTrackColor: outline.withValues(alpha: 0.35),
      ),
      dividerTheme: DividerThemeData(
        color: outline.withValues(alpha: 0.55),
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
    );
  }
}

ThemeMode themeModeFrom(String value) {
  switch (value) {
    case 'light':
      return ThemeMode.light;
    case 'system':
      return ThemeMode.system;
    default:
      return ThemeMode.dark;
  }
}
