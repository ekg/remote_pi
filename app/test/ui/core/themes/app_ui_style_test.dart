// Material 3 redesign — design-system regression tests.
//
// These pin the contract the Settings controls rely on:
//  * every choice round-trips through its persisted string and falls back
//    safely on garbage (a bad stored value must never break the build);
//  * a dynamic (wallpaper) seed really re-colours the app, and the derived
//    AppColors stay readable (accent vs background contrast);
//  * the typography choices reach real TextStyle/ThemeData values, so
//    Settings is not decorative.

import 'package:app/ui/core/themes/themes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppUiStyle enum round-trips', () {
    test('every enum persists by name and parses back', () {
      for (final v in AppSansFont.values) {
        expect(AppSansFont.fromName(v.name), v);
      }
      for (final v in AppMonoFont.values) {
        expect(AppMonoFont.fromName(v.name), v);
      }
      for (final v in AppLineHeight.values) {
        expect(AppLineHeight.fromName(v.name), v);
      }
      for (final v in AppDensity.values) {
        expect(AppDensity.fromName(v.name), v);
      }
    });

    test('unknown / null values fall back instead of throwing', () {
      expect(AppSansFont.fromName(null), AppSansFont.systemDefault);
      expect(AppSansFont.fromName('comic-sans'), AppSansFont.systemDefault);
      expect(AppMonoFont.fromName(null), AppMonoFont.courier);
      expect(AppLineHeight.fromName('1.9'), AppLineHeight.normal);
      expect(AppDensity.fromName(null), AppDensity.comfortable);
    });

    test('copyWith replaces one field and keeps equality honest', () {
      const base = AppUiStyle();
      final wider = base.copyWith(monoFont: AppMonoFont.jetBrainsMono);
      expect(wider.monoFont, AppMonoFont.jetBrainsMono);
      expect(wider.sansFont, base.sansFont);
      expect(wider.lineHeight, base.lineHeight);
      expect(wider.density, base.density);
      expect(wider, isNot(base));
      expect(base.copyWith(), base);
    });

    test('legacy style reproduces the pre-redesign look', () {
      expect(AppUiStyle.legacy.monoFont, AppMonoFont.courier);
      expect(AppUiStyle.legacy.lineHeight, AppLineHeight.tight);
      expect(AppUiStyle.legacy.sansFont, AppSansFont.systemDefault);
    });
  });

  group('Material 3 theme building', () {
    test('themes are Material 3 and expose both extensions', () {
      for (final theme in [buildLightTheme(), buildDarkTheme()]) {
        expect(theme.useMaterial3, isTrue);
        expect(theme.extension<AppColors>(), isNotNull);
        expect(theme.extension<AppTypography>(), isNotNull);
      }
    });

    test('a dynamic seed re-colours the palette', () {
      const seed = Color(0xFFB00020); // wallpaper-ish crimson
      final plain = buildLightTheme();
      final dynamic = buildLightTheme(dynamicSeed: seed);

      expect(
        dynamic.colorScheme.primary,
        isNot(plain.colorScheme.primary),
        reason: 'the wallpaper accent must reach the ColorScheme',
      );
      expect(
        dynamic.extension<AppColors>()!.accent,
        dynamic.colorScheme.primary,
      );
    });

    test('derived colors keep accent/background and text contrast usable', () {
      for (final brightness in Brightness.values) {
        final theme = buildLightTheme(
          dynamicSeed: const Color(0xFF2E7D32),
        );
        final dark = buildDarkTheme(dynamicSeed: const Color(0xFF2E7D32));
        final colors = (brightness == Brightness.light ? theme : dark)
            .extension<AppColors>()!;
        // Accent is used as a label/fill on `bg`; text sits on `bg` too.
        final accentContrast = _contrast(colors.accent, colors.bg);
        final textContrast = _contrast(colors.text, colors.bg);
        expect(
          accentContrast,
          greaterThan(2.5),
          reason: 'accent vs bg too low in $brightness',
        );
        expect(
          textContrast,
          greaterThan(7.0),
          reason: 'body text vs bg too low in $brightness',
        );
      }
    });

    test('font family and line height reach the concrete styles', () {
      const style = AppUiStyle(
        sansFont: AppSansFont.manrope,
        monoFont: AppMonoFont.jetBrainsMono,
        lineHeight: AppLineHeight.loose,
      );
      final theme = buildLightTheme(style: style);
      final typo = theme.extension<AppTypography>()!;

      expect(typo.sansBody.fontFamily, AppSansFont.manrope.family);
      expect(typo.assistantBody.fontFamily, AppSansFont.manrope.family);
      expect(typo.mono.fontFamily, AppMonoFont.jetBrainsMono.family);
      expect(typo.sansBody.height, AppLineHeight.loose.factor);
      expect(typo.assistantBody.height, greaterThanOrEqualTo(1.4));
    });

    test('assistant prose is larger and no denser than UI body text', () {
      final typo = buildLightTheme().extension<AppTypography>()!;
      expect(
        typo.assistantBody.fontSize,
        greaterThanOrEqualTo(typo.sansBody.fontSize!),
      );
      expect(
        typo.assistantBody.height,
        greaterThanOrEqualTo(1.4),
        reason: 'agent replies must not render at the dense code leading',
      );
    });

    test('density reaches VisualDensity', () {
      final compact = buildLightTheme(
        style: const AppUiStyle(density: AppDensity.compact),
      );
      final spacious = buildLightTheme(
        style: const AppUiStyle(density: AppDensity.spacious),
      );
      expect(compact.visualDensity, AppDensity.compact.visualDensity);
      expect(spacious.visualDensity, AppDensity.spacious.visualDensity);
      expect(
        spacious.visualDensity.vertical,
        greaterThan(compact.visualDensity.vertical),
      );
    });

    test('dark theme stays dark and light theme light with any seed', () {
      expect(buildDarkTheme(dynamicSeed: Colors.yellow).brightness, Brightness.dark);
      expect(buildLightTheme(dynamicSeed: Colors.black).brightness, Brightness.light);
    });
  });
}

/// WCAG relative-luminance contrast ratio, used only to keep the derived
/// dynamic palette honest.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
