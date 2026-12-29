import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Thème Collect Story — parité Kotlin `core/theme/Color.kt` + `Theme.kt`.
///
/// `CollectPalette` reprend les champs de `CollectStoryPalette` (référence
/// Android native). `AppColors` expose la palette sombre en constantes pour
/// compatibilité avec les usages `const` existants ; les widgets qui doivent
/// suivre le mode clair utilisent [CollectTheme.of] / [context.palette].
@immutable
class CollectPalette {
  const CollectPalette({
    required this.isDark,
    required this.primary,
    required this.primaryDark,
    required this.background,
    required this.backgroundSecondary,
    required this.backgroundTertiary,
    required this.backgroundElevated,
    required this.bottomBar,
    required this.surface,
    required this.surfaceVariant,
    required this.border,
    required this.hairline,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textDisabled,
    required this.ctaContainer,
    required this.ctaContent,
    required this.accentGold,
    required this.accentPurple,
    required this.accentBlue,
    required this.accentGreen,
    required this.accentOrange,
    required this.accentPink,
    required this.accentCyan,
    required this.xpBackground,
    required this.success,
    required this.error,
    required this.warning,
    required this.info,
    required this.statRed,
    required this.statYellow,
    required this.statGreen,
    required this.statPink,
    required this.statOrange,
    required this.statBlue,
    required this.statPurple,
    required this.statCyan,
    required this.statSlate,
    required this.chartPalette,
    required this.heatmapPalette,
  });

  final bool isDark;
  final Color primary;
  final Color primaryDark;
  final Color background;
  final Color backgroundSecondary;
  final Color backgroundTertiary;
  final Color backgroundElevated;
  final Color bottomBar;
  final Color surface;
  final Color surfaceVariant;
  final Color border;
  final Color hairline;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color textDisabled;
  final Color ctaContainer;
  final Color ctaContent;
  final Color accentGold;
  final Color accentPurple;
  final Color accentBlue;
  final Color accentGreen;
  final Color accentOrange;
  final Color accentPink;
  final Color accentCyan;
  final Color xpBackground;
  final Color success;
  final Color error;
  final Color warning;
  final Color info;
  final Color statRed;
  final Color statYellow;
  final Color statGreen;
  final Color statPink;
  final Color statOrange;
  final Color statBlue;
  final Color statPurple;
  final Color statCyan;
  final Color statSlate;
  final List<Color> chartPalette;
  final List<Color> heatmapPalette;
}

/// Palette sombre — valeurs exactes `DarkCollectPalette` Kotlin.
const kDarkCollectPalette = CollectPalette(
  isDark: true,
  primary: Color(0xFFE50914),
  primaryDark: Color(0xFFB20710),
  background: Color(0xFF08080A),
  backgroundSecondary: Color(0xFF101014),
  backgroundTertiary: Color(0xFF18181D),
  backgroundElevated: Color(0xFF282832),
  bottomBar: Color(0xFF0B0B0E),
  surface: Color(0xFF121216),
  surfaceVariant: Color(0xFF1B1B21),
  border: Color(0xFF2A2A34),
  hairline: Color(0xFF212129),
  textPrimary: Color(0xFFF6F6FA),
  textSecondary: Color(0xFFA7A7B2),
  textTertiary: Color(0xFF767680),
  textDisabled: Color(0xFF4A4A54),
  ctaContainer: Color(0xFFF5F5F7),
  ctaContent: Color(0xFF08080A),
  accentGold: Color(0xFFF5C518),
  accentPurple: Color(0xFF9E7BFF),
  accentBlue: Color(0xFF409CFF),
  accentGreen: Color(0xFF32D74B),
  accentOrange: Color(0xFFFF9F0A),
  accentPink: Color(0xFFFF375F),
  accentCyan: Color(0xFF64D2FF),
  xpBackground: Color(0xFF241E0D),
  success: Color(0xFF32D74B),
  error: Color(0xFFFF453A),
  warning: Color(0xFFFF9F0A),
  info: Color(0xFF64D2FF),
  statRed: Color(0xFFE50914),
  statYellow: Color(0xFFF5C518),
  statGreen: Color(0xFF32D74B),
  statPink: Color(0xFFFF375F),
  statOrange: Color(0xFFFF9F0A),
  statBlue: Color(0xFF409CFF),
  statPurple: Color(0xFFBF5AF2),
  statCyan: Color(0xFF64D2FF),
  statSlate: Color(0xFF8E8E93),
  chartPalette: [
    Color(0xFFE50914),
    Color(0xFFFF9F0A),
    Color(0xFF32D74B),
    Color(0xFF409CFF),
    Color(0xFFBF5AF2),
    Color(0xFF8E8E93),
  ],
  heatmapPalette: [
    Color(0xFF17171C),
    Color(0xFF4D1418),
    Color(0xFF84171D),
    Color(0xFFBA1019),
    Color(0xFFE50914),
  ],
);

/// Palette claire — valeurs exactes `LightCollectPalette` Kotlin.
const kLightCollectPalette = CollectPalette(
  isDark: false,
  primary: Color(0xFFD60A14),
  primaryDark: Color(0xFFA8070F),
  background: Color(0xFFF7F7FA),
  backgroundSecondary: Color(0xFFEFEFF4),
  backgroundTertiary: Color(0xFFE6E6EC),
  backgroundElevated: Color(0xFFDADAE3),
  bottomBar: Color(0xFFFFFFFF),
  surface: Color(0xFFFFFFFF),
  surfaceVariant: Color(0xFFECECF2),
  border: Color(0xFFE2E2E8),
  hairline: Color(0xFFE5E5EB),
  textPrimary: Color(0xFF111114),
  textSecondary: Color(0xFF5A5A62),
  textTertiary: Color(0xFF8A8A93),
  textDisabled: Color(0xFFB6B6BF),
  ctaContainer: Color(0xFF111114),
  ctaContent: Color(0xFFFFFFFF),
  accentGold: Color(0xFFB88600),
  accentPurple: Color(0xFF7C3AED),
  accentBlue: Color(0xFF0071E3),
  accentGreen: Color(0xFF1D9A38),
  accentOrange: Color(0xFFD97706),
  accentPink: Color(0xFFE11D48),
  accentCyan: Color(0xFF0284C7),
  xpBackground: Color(0xFFFFF5D1),
  success: Color(0xFF168A30),
  error: Color(0xFFDC2626),
  warning: Color(0xFFD97706),
  info: Color(0xFF0284C7),
  statRed: Color(0xFFD60A14),
  statYellow: Color(0xFFC28E00),
  statGreen: Color(0xFF1D9A38),
  statPink: Color(0xFFE11D48),
  statOrange: Color(0xFFD97706),
  statBlue: Color(0xFF0071E3),
  statPurple: Color(0xFF7C3AED),
  statCyan: Color(0xFF0284C7),
  statSlate: Color(0xFF6B6B74),
  chartPalette: [
    Color(0xFFD60A14),
    Color(0xFFD97706),
    Color(0xFF1D9A38),
    Color(0xFF0071E3),
    Color(0xFF7C3AED),
    Color(0xFF6B6B74),
  ],
  heatmapPalette: [
    Color(0xFFE6E6EC),
    Color(0xFFFAD1D4),
    Color(0xFFF39196),
    Color(0xFFE84A52),
    Color(0xFFD60A14),
  ],
);

/// Accès palette courante — équivalent de `CollectTheme.colors` Compose.
abstract final class CollectTheme {
  static CollectPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? kDarkCollectPalette
          : kLightCollectPalette;
}

extension CollectPaletteContext on BuildContext {
  /// Palette active selon le thème courant (dark/light).
  CollectPalette get palette => CollectTheme.of(this);

  /// [AppTextStyles] recoloré pour la palette active.
  TextStyle textStyle(TextStyle base) {
    final p = palette;
    final color = base.color == AppColors.textPrimary
        ? p.textPrimary
        : base.color == AppColors.textSecondary
            ? p.textSecondary
            : base.color == AppColors.textTertiary
                ? p.textTertiary
                : base.color;
    return base.copyWith(color: color);
  }
}

/// Constantes de la palette sombre — doivent rester synchronisées avec
/// [kDarkCollectPalette] (Dart n'autorise pas l'accès de champs en `const`).
class AppColors {
  AppColors._();

  // Primary Colors
  static const Color primary = Color(0xFFE50914);
  static const Color primaryDark = Color(0xFFB20710);
  static const Color primaryLight = Color(0xFFFF3B30);

  // Background Colors
  static const Color background = Color(0xFF08080A);
  static const Color backgroundSecondary = Color(0xFF101014);
  static const Color backgroundTertiary = Color(0xFF18181D);
  static const Color backgroundElevated = Color(0xFF282832);
  static const Color bottomBar = Color(0xFF0B0B0E);

  // Surface Colors
  static const Color surface = Color(0xFF121216);
  static const Color surfaceVariant = Color(0xFF1B1B21);
  static const Color border = Color(0xFF2A2A34);
  static const Color hairline = Color(0xFF212129);

  // Text Colors
  static const Color textPrimary = Color(0xFFF6F6FA);
  static const Color textSecondary = Color(0xFFA7A7B2);
  static const Color textTertiary = Color(0xFF767680);
  static const Color textDisabled = Color(0xFF4A4A54);

  // CTA (boutons clairs sur fond sombre, parité Kotlin)
  static const Color ctaContainer = Color(0xFFF5F5F7);
  static const Color ctaContent = Color(0xFF08080A);

  // Accent Colors
  static const Color accentGold = Color(0xFFF5C518);
  static const Color accentPurple = Color(0xFF9E7BFF);
  static const Color accentBlue = Color(0xFF409CFF);
  static const Color accentGreen = Color(0xFF32D74B);
  static const Color accentOrange = Color(0xFFFF9F0A);
  static const Color accentPink = Color(0xFFFF375F);
  static const Color accentCyan = Color(0xFF64D2FF);

  // XP Colors
  static const Color xpPrimary = Color(0xFFF5C518);
  static const Color xpBackground = Color(0xFF241E0D);
  static const Color xpGradientStart = Color(0xFFF5C518);
  static const Color xpGradientEnd = Color(0xFFFFA500);

  // Stat Colors (parité Kotlin)
  static const Color statRed = Color(0xFFE50914);
  static const Color statYellow = Color(0xFFF5C518);
  static const Color statGreen = Color(0xFF32D74B);
  static const Color statPink = Color(0xFFFF375F);
  static const Color statOrange = Color(0xFFFF9F0A);
  static const Color statBlue = Color(0xFF409CFF);
  static const Color statPurple = Color(0xFFBF5AF2);
  static const Color statCyan = Color(0xFF64D2FF);
  static const Color statSlate = Color(0xFF8E8E93);

  // Chart & Heatmap palettes (parité Kotlin)
  static const List<Color> chartPalette = [
    Color(0xFFE50914),
    Color(0xFFFF9F0A),
    Color(0xFF32D74B),
    Color(0xFF409CFF),
    Color(0xFFBF5AF2),
    Color(0xFF8E8E93),
  ];
  static const List<Color> heatmapPalette = [
    Color(0xFF17171C),
    Color(0xFF4D1418),
    Color(0xFF84171D),
    Color(0xFFBA1019),
    Color(0xFFE50914),
  ];

  // Badge Colors
  static const Color badgeBronze = Color(0xFFCD7F32);
  static const Color badgeSilver = Color(0xFFC0C0C0);
  static const Color badgeGold = Color(0xFFF5C518);
  static const Color badgePlatinum = Color(0xFFE5E4E2);
  static const Color badgeDiamond = Color(0xFFB9F2FF);

  // Status Colors
  static const Color success = Color(0xFF32D74B);
  static const Color error = Color(0xFFFF453A);
  static const Color warning = Color(0xFFFF9F0A);
  static const Color info = Color(0xFF64D2FF);

  // Genre Colors
  static const Map<String, Color> genreColors = {
    'action': Color(0xFFE74C3C),
    'adventure': Color(0xFF3498DB),
    'animation': Color(0xFF9B59B6),
    'comedy': Color(0xFFF1C40F),
    'crime': Color(0xFF34495E),
    'documentary': Color(0xFF1ABC9C),
    'drama': Color(0xFFE67E22),
    'family': Color(0xFF2ECC71),
    'fantasy': Color(0xFF9B59B6),
    'history': Color(0xFF795548),
    'horror': Color(0xFF2C3E50),
    'music': Color(0xFF1ABC9C),
    'mystery': Color(0xFF8E44AD),
    'romance': Color(0xFFFF6B9D),
    'science fiction': Color(0xFF00BCD4),
    'thriller': Color(0xFFE74C3C),
    'war': Color(0xFF7F8C8D),
    'western': Color(0xFFD35400),
  };

  // Glassmorphism Colors
  static const Color glassWhite = Color(0x1AFFFFFF);
  static const Color glassBlack = Color(0x1A000000);
  static const Color glassSurface = Color(0xCC121216);

  // Gradient Colors
  static const Gradient premiumGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE50914), Color(0xFFB20710)],
  );

  static const Gradient xpGradient = LinearGradient(
    colors: [xpGradientStart, xpGradientEnd],
  );

  static const Gradient darkGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Colors.transparent, Color(0xFF08080A)],
  );

  // Shadow Colors
  static const Color shadowLight = Color(0x1A000000);
  static const Color shadowMedium = Color(0x33000000);
  static const Color shadowHeavy = Color(0x66000000);

  // Memory Phase Colors
  static const Color memoryChildhood = Color(0xFFFFB74D);
  static const Color memoryTeen = Color(0xFF4FC3F7);
  static const Color memoryAdult = Color(0xFF81C784);
  static const Color memoryRecent = Color(0xFFE57373);

  // Premium Accents
  static const Color premiumCrown = Color(0xFFF5C518);
  static const Color premiumGlow = Color(0x33E50914);
}

class AppTextStyles {
  AppTextStyles._();

  // Display Styles
  static const TextStyle displayLarge = TextStyle(
    fontSize: 44,
    fontWeight: FontWeight.bold,
    color: AppColors.textPrimary,
    letterSpacing: -0.5,
  );

  static const TextStyle displayMedium = TextStyle(
    fontSize: 34,
    fontWeight: FontWeight.bold,
    color: AppColors.textPrimary,
    letterSpacing: -0.5,
  );

  static const TextStyle displaySmall = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.bold,
    color: AppColors.textPrimary,
    letterSpacing: -0.4,
  );

  // Headline Styles
  static const TextStyle headlineLarge = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.bold,
    color: AppColors.textPrimary,
  );

  static const TextStyle headlineMedium = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle headlineSmall = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  // Title Styles
  static const TextStyle titleLarge = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const TextStyle titleMedium = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  static const TextStyle titleSmall = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  // Body Styles
  static const TextStyle bodyLarge = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.normal,
    color: AppColors.textPrimary,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.normal,
    color: AppColors.textPrimary,
  );

  static const TextStyle bodySmall = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.normal,
    color: AppColors.textSecondary,
  );

  // Label Styles
  static const TextStyle labelLarge = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
    letterSpacing: 0.5,
  );

  static const TextStyle labelMedium = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
    letterSpacing: 0.5,
  );

  static const TextStyle labelSmall = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w500,
    color: AppColors.textTertiary,
    letterSpacing: 0.5,
  );

  // XP Styles
  static const TextStyle xpTitle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.bold,
    color: AppColors.xpPrimary,
    shadows: [
      Shadow(
        color: AppColors.xpPrimary,
        blurRadius: 8,
      ),
    ],
  );

  static const TextStyle levelTitle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.bold,
    color: AppColors.accentGold,
    shadows: [
      Shadow(
        color: AppColors.accentGold,
        blurRadius: 10,
      ),
    ],
  );
}

class AppTheme {
  AppTheme._();

  /// Construit un [ThemeData] à partir d'une palette — équivalent du
  /// `darkColorScheme` / `lightColorScheme` Kotlin + composants partagés.
  static ThemeData _buildTheme(CollectPalette p) {
    final isDark = p.isDark;
    final overlay =
        isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

    final colorScheme = (isDark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
      primary: p.primary,
      onPrimary: Colors.white,
      primaryContainer: p.primaryDark,
      onPrimaryContainer: Colors.white,
      secondary: p.accentPurple,
      onSecondary: Colors.white,
      tertiary: isDark ? p.accentGold : p.accentOrange,
      onTertiary: isDark ? Colors.black : Colors.white,
      surface: p.surface,
      onSurface: p.textPrimary,
      surfaceContainerLowest: isDark ? p.background : Colors.white,
      surfaceContainerLow: isDark ? p.backgroundSecondary : p.background,
      surfaceContainerHigh: p.surfaceVariant,
      surfaceContainerHighest: p.backgroundElevated,
      surfaceTint: Colors.transparent,
      outline: p.border,
      outlineVariant: p.hairline,
      error: p.error,
      onError: Colors.white,
    );

    final textTheme = TextTheme(
      displayLarge:
          AppTextStyles.displayLarge.copyWith(color: p.textPrimary),
      displayMedium:
          AppTextStyles.displayMedium.copyWith(color: p.textPrimary),
      displaySmall:
          AppTextStyles.displaySmall.copyWith(color: p.textPrimary),
      headlineLarge:
          AppTextStyles.headlineLarge.copyWith(color: p.textPrimary),
      headlineMedium:
          AppTextStyles.headlineMedium.copyWith(color: p.textPrimary),
      headlineSmall:
          AppTextStyles.headlineSmall.copyWith(color: p.textPrimary),
      titleLarge: AppTextStyles.titleLarge.copyWith(color: p.textPrimary),
      titleMedium:
          AppTextStyles.titleMedium.copyWith(color: p.textPrimary),
      titleSmall:
          AppTextStyles.titleSmall.copyWith(color: p.textSecondary),
      bodyLarge: AppTextStyles.bodyLarge.copyWith(color: p.textPrimary),
      bodyMedium: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
      bodySmall: AppTextStyles.bodySmall.copyWith(color: p.textSecondary),
      labelLarge: AppTextStyles.labelLarge.copyWith(color: p.textPrimary),
      labelMedium:
          AppTextStyles.labelMedium.copyWith(color: p.textSecondary),
      labelSmall: AppTextStyles.labelSmall.copyWith(color: p.textTertiary),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: p.background,

      // Text Theme
      textTheme: textTheme,

      // AppBar Theme
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: p.textPrimary,
        elevation: 0,
        centerTitle: true,
        systemOverlayStyle: overlay,
        titleTextStyle:
            AppTextStyles.headlineMedium.copyWith(color: p.textPrimary),
      ),

      // Card Theme
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: isDark ? 4 : 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),

      // Bottom Navigation Theme (parité Kotlin `bottomBar`)
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: p.bottomBar,
        selectedItemColor: p.primary,
        unselectedItemColor: p.textTertiary,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),

      // Input Decoration Theme
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.error, width: 2),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle:
            AppTextStyles.bodyMedium.copyWith(color: p.textTertiary),
      ),

      // Elevated Button Theme
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: AppTextStyles.labelLarge.copyWith(color: Colors.white),
        ),
      ),

      // Outlined Button Theme
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          side: BorderSide(color: p.textTertiary),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: AppTextStyles.labelLarge.copyWith(color: p.textPrimary),
        ),
      ),

      // Text Button Theme
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primary,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          textStyle: AppTextStyles.labelLarge.copyWith(color: p.primary),
        ),
      ),

      // Chip Theme
      chipTheme: ChipThemeData(
        backgroundColor: p.surface,
        selectedColor: p.primary,
        labelStyle:
            AppTextStyles.labelMedium.copyWith(color: p.textSecondary),
        secondaryLabelStyle:
            AppTextStyles.labelMedium.copyWith(color: p.textPrimary),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),

      // Slider Theme
      sliderTheme: SliderThemeData(
        activeTrackColor: p.primary,
        inactiveTrackColor: p.surface,
        thumbColor: p.primary,
        overlayColor: p.primary.withAlpha(32),
      ),

      // Progress Indicator Theme
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primary,
        circularTrackColor: p.surface,
      ),

      // Divider Theme (hairline Kotlin)
      dividerTheme: DividerThemeData(
        color: p.hairline,
        thickness: 0.5,
        space: 1,
      ),

      // SnackBar Theme
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.surfaceVariant,
        contentTextStyle:
            AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        behavior: SnackBarBehavior.floating,
      ),

      // Dialog Theme
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }

  static ThemeData get darkTheme => _buildTheme(kDarkCollectPalette);

  /// Thème clair complet — palette `LightCollectPalette` Kotlin (remplace
  /// l'ancien thème générique basé sur un seed Material 3).
  static ThemeData get lightTheme => _buildTheme(kLightCollectPalette);
}
