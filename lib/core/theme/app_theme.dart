import 'package:flutter/material.dart';
import 'app_colors.dart';

const _font = 'NotoSansArabic';

class AppTheme {
  AppTheme._();

  static const double radius = 12;
  static const double minTapHeight = 44;

  static ThemeData get dark => _build(Brightness.dark);
  static ThemeData get light => _build(Brightness.light);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    // Surface containers, outlines and onSurfaceVariant are pinned to the
    // palette so M3 doesn't derive off-palette (brownish/purple) tones.
    final colorScheme = isDark
        ? const ColorScheme.dark(
            primary: AppColors.gold,
            onPrimary: AppColors.charcoal,
            secondary: AppColors.goldDark,
            onSecondary: AppColors.warmWhite,
            surface: AppColors.charcoalLight,
            onSurface: AppColors.warmWhite,
            onSurfaceVariant: Color(0xFFCFC9BF),
            surfaceContainerLowest: AppColors.charcoal,
            surfaceContainerLow: AppColors.charcoal,
            surfaceContainer: AppColors.charcoalLight,
            surfaceContainerHigh: AppColors.charcoalLight,
            surfaceContainerHighest: AppColors.charcoalLighter,
            outline: Color(0xFF6E6E8F),
            outlineVariant: Color(0xFF3A3A5C),
            error: AppColors.danger,
            onError: AppColors.warmWhite,
          )
        : const ColorScheme.light(
            primary: AppColors.goldDark,
            onPrimary: AppColors.warmWhite,
            secondary: AppColors.gold,
            onSecondary: AppColors.charcoal,
            surface: AppColors.lightSurface,
            onSurface: AppColors.lightText,
            error: AppColors.danger,
            onError: AppColors.warmWhite,
          );

    final scaffoldBg = isDark ? AppColors.charcoal : AppColors.lightBg;
    final cardColor = isDark ? AppColors.charcoalLight : AppColors.lightSurface;
    final textColor = isDark ? AppColors.warmWhite : AppColors.lightText;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBg,
      canvasColor: scaffoldBg,
      cardColor: cardColor,
      fontFamily: _font,
      textTheme: Typography.material2021(
        platform: TargetPlatform.windows,
      ).black.apply(bodyColor: textColor, displayColor: textColor),
      listTileTheme: ListTileThemeData(
        leadingAndTrailingTextStyle: TextStyle(
          fontFamily: _font,
          fontSize: 15,
          color: colorScheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        foregroundColor: textColor,
        elevation: 0,
        centerTitle: false,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          // M3 default (onSurface @ 0.38) measured 2.9:1; keep disabled labels legible.
          disabledBackgroundColor: colorScheme.onSurface.withValues(
            alpha: 0.12,
          ),
          disabledForegroundColor: colorScheme.onSurface.withValues(alpha: 0.6),
          minimumSize: const Size(64, minTapHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          textStyle: const TextStyle(
            fontFamily: _font,
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, minTapHeight),
          side: BorderSide(color: colorScheme.primary),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, minTapHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.charcoalLighter : AppColors.lightSurface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          // Full outline (>= 3:1): the fill alone barely differs from card surfaces.
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: (isDark ? AppColors.warmWhite : AppColors.lightText).withValues(
          alpha: 0.08,
        ),
        thickness: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? AppColors.charcoalLighter : AppColors.lightBg,
        labelStyle: TextStyle(fontFamily: _font, color: textColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cardColor,
        selectedIconTheme: const IconThemeData(color: AppColors.gold),
        selectedLabelTextStyle: const TextStyle(
          fontFamily: _font,
          color: AppColors.gold,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: cardColor,
        contentTextStyle: TextStyle(fontFamily: _font, color: textColor),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius + 4),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}
