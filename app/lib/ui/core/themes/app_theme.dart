import 'package:flutter/material.dart';

import 'package:app/ui/core/themes/app_colors.dart';
import 'package:app/ui/core/themes/app_typography.dart';
import 'package:app/ui/core/themes/app_ui_style.dart';

/// Seed used to generate the Material 3 [ColorScheme] when the platform has no
/// dynamic (wallpaper-derived) colors — Android < 12, iOS, or a device whose
/// OEM disabled Monet. It is the app's brand accent, so a non-Monet device
/// still looks like Remote Pi.
const Color kBrandSeed = Color(0xFF00D4FF);

/// Build the [ColorScheme] for [brightness].
///
/// [dynamicSeed] is a wallpaper-derived accent from `dynamic_color` (Android
/// 12+ / Monet). We seed M3 from it rather than adopting the OS scheme object
/// verbatim: `ColorScheme.fromSeed` fills every M3 role (including the
/// `surfaceContainer*` tones this app reads) and guarantees AA contrast pairs,
/// while the OS value still decides the hue the user sees.
ColorScheme appColorScheme({required Brightness brightness, Color? dynamicSeed}) {
  return ColorScheme.fromSeed(
    seedColor: dynamicSeed ?? kBrandSeed,
    brightness: brightness,
  );
}

/// Builds the [ThemeData] for a given palette / typography / style triple.
///
/// Material 3 (`useMaterial3`) drives framework widgets; the semantic
/// [AppColors] / [AppTypography] extensions keep every app widget reading
/// `context.colors.*` / `context.typo.*` unchanged. Widget text styles follow
/// the user's chosen font family, line height and density.
ThemeData _buildTheme({
  required Brightness brightness,
  required AppColors colors,
  required AppTypography typo,
  required AppUiStyle style,
  required ColorScheme scheme,
}) {
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    visualDensity: style.density.visualDensity,
  );

  return base.copyWith(
    scaffoldBackgroundColor: colors.bg,
    dividerColor: colors.border,
    // Chat text and every label come from AppTypography, which already bakes
    // the user's family/line-height choices in.
    textTheme: base.textTheme
        .apply(
          fontFamily: style.sansFont.family,
          bodyColor: colors.text,
          displayColor: colors.text,
        )
        .copyWith(
          bodyMedium: typo.sansBody,
          bodySmall: typo.monoSmall,
        ),
    extensions: <ThemeExtension<dynamic>>[colors, typo],
    appBarTheme: AppBarTheme(
      backgroundColor: colors.bg,
      foregroundColor: colors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: style.sansFont.family,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: colors.text,
        letterSpacing: -0.2,
      ),
    ),
    // M3 sheets/dialogs/menus get the same tonal surfaces as the rest of the
    // app instead of the default elevation tints, which fight the flat look.
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: colors.border,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: colors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.surface,
      contentTextStyle: typo.sansBody.copyWith(color: colors.text),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.border),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: colors.muted2,
      textColor: colors.text,
      visualDensity: style.density.visualDensity,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.inputFill,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(19),
        borderSide: BorderSide(color: colors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(19),
        borderSide: BorderSide(color: colors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(19),
        borderSide: BorderSide(color: colors.accent, width: 1.2),
      ),
      hintStyle: TextStyle(
        color: colors.muted,
        fontFamily: style.monoFont.family,
        fontSize: 13,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: colors.accent,
        selectedForegroundColor: colors.onAccent,
        foregroundColor: colors.text,
        side: BorderSide(color: colors.border),
      ),
    ),
    splashFactory: InkSparkle.splashFactory,
  );
}

/// Dark theme.
///
/// [dynamicSeed] is the Android 12+ wallpaper accent (null → brand seed), and
/// [style] carries the user's typography/density choices. Without a dynamic
/// seed the app's original hand-tuned dark palette is used verbatim, so
/// existing users see no change until they ask for one.
ThemeData buildDarkTheme({Color? dynamicSeed, AppUiStyle? style}) {
  final s = style ?? AppUiStyle.legacy;
  final scheme = appColorScheme(
    brightness: Brightness.dark,
    dynamicSeed: dynamicSeed,
  );
  final colors = dynamicSeed == null
      ? AppColors.dark
      : AppColors.fromScheme(scheme);
  return _buildTheme(
    brightness: Brightness.dark,
    colors: colors,
    typo: AppTypography.fromColors(
      colors,
      monoColor: dynamicSeed == null ? const Color(0xFFE6E6E6) : colors.text,
      style: s,
    ),
    style: s,
    scheme: scheme,
  );
}

/// Light theme. See [buildDarkTheme] for the parameter contract.
ThemeData buildLightTheme({Color? dynamicSeed, AppUiStyle? style}) {
  final s = style ?? AppUiStyle.legacy;
  final scheme = appColorScheme(
    brightness: Brightness.light,
    dynamicSeed: dynamicSeed,
  );
  final colors = dynamicSeed == null
      ? AppColors.light
      : AppColors.fromScheme(scheme);
  return _buildTheme(
    brightness: Brightness.light,
    colors: colors,
    typo: AppTypography.fromColors(colors, monoColor: colors.text, style: s),
    style: s,
    scheme: scheme,
  );
}
