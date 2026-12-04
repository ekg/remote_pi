import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:app/ui/core/themes/app_colors.dart';
import 'package:app/ui/core/themes/app_ui_style.dart';

/// Monospace font family — used for code, terminal-style chrome, and the
/// app's fixed-width surfaces.
///
/// **To swap the app font, change this one line.** Bundle a real font in
/// `pubspec.yaml` under this family name (e.g. JetBrains Mono) and it flows
/// everywhere automatically. `'Courier'` is the platform fallback.
///
/// Users can override this at runtime from Settings → Typography
/// ([AppMonoFont]); this constant remains the default and the value used by
/// tests that don't build a theme.
const String kMonoFamily = 'Courier';

/// Sans family for body/system text. `null` → the platform default sans.
/// Set to a bundled family name to override globally.
const String? kSansFamily = null;

/// Brand wordmark style — the "Remote Pi" marca. **Always Inter** (the
/// wireframe's `RP_SANS`: `screens.jsx` renders the title in `RP_SANS` bold),
/// served via the `google_fonts` package so it renders identically on iOS and
/// Android. This is the ONE font that must stay constant everywhere the product
/// name appears (Home title, onboarding, splash) — never substitute the
/// mono/system font for it.
///
/// **To change the brand font, change this one call** (e.g. `GoogleFonts.x`).
///
/// Returns a runtime [TextStyle] (Google Fonts can't be `const`); pass the
/// brightness-appropriate [color] from `context.colors.text`.
TextStyle brandTextStyle({
  required double fontSize,
  FontWeight fontWeight = FontWeight.w700,
  Color? color,
  double? letterSpacing,
  double? height,
}) {
  return GoogleFonts.inter(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
  );
}

/// Typographic styles for the app, themed per brightness (colors baked in so
/// the common case — `context.typo.mono` — is correct without a `.copyWith`).
///
/// This is the SINGLE source of truth for text styles. Widgets read
/// `context.typo.<style>` and `.copyWith(...)` only for one-off size/weight
/// tweaks — never re-declaring `fontFamily`.
///
/// Registered on [ThemeData.extensions]; resolve via
/// `Theme.of(context).extension<AppTypography>()`.
@immutable
class AppTypography extends ThemeExtension<AppTypography> {
  const AppTypography({
    required this.mono,
    required this.monoSmall,
    required this.sansBody,
    TextStyle? assistantBody,
  }) : assistantBody = assistantBody ?? sansBody;

  /// Primary monospace style (chat code, terminal chrome). Was `kMonoStyle`.
  final TextStyle mono;

  /// Small monospace style (captions, metadata). Was `kMonoSmall`.
  final TextStyle monoSmall;

  /// Sans body text. Was `kSansBody`.
  final TextStyle sansBody;

  /// Assistant reply prose — the most-read text in the app.
  ///
  /// Readability of long agent answers is the reason this style exists
  /// separately from [sansBody]: prose in the platform sans at a comfortable
  /// measure and the user's chosen line height, rather than the dense
  /// monospace the app used to render replies in. Inline/fenced code inside it
  /// still uses [mono].
  final TextStyle assistantBody;

  /// Build the style set for a given color palette so text colors track the
  /// active theme. [monoColor] is the resting mono text color (was the
  /// hardcoded `0xFFE6E6E6` in dark).
  ///
  /// [style] carries the user's Typography settings: family choices and line
  /// height. The defaults reproduce the pre-redesign look exactly
  /// ([AppUiStyle.legacy]).
  factory AppTypography.fromColors(
    AppColors c, {
    required Color monoColor,
    AppUiStyle style = AppUiStyle.legacy,
  }) {
    final monoFamily = style.monoFont.family;
    final sansFamily = style.sansFont.family;
    final leading = style.lineHeight.factor;
    return AppTypography(
      mono: TextStyle(
        fontFamily: monoFamily,
        fontSize: 12.5,
        color: monoColor,
        // Code keeps a tighter leading than prose: it is read line by line.
        height: leading == AppLineHeight.loose.factor ? 1.6 : 1.5,
        letterSpacing: 0,
      ),
      monoSmall: TextStyle(
        fontFamily: monoFamily,
        fontSize: 11.0,
        color: c.muted2,
        height: 1.4,
      ),
      sansBody: TextStyle(
        fontFamily: sansFamily,
        fontSize: 14.0,
        color: c.text,
        height: leading,
        letterSpacing: -0.1,
      ),
      // Slightly larger than sansBody: agent replies are read at length, and
      // 15/1.5 is the smallest comfortable long-form body on a phone.
      assistantBody: TextStyle(
        fontFamily: sansFamily,
        fontSize: 15.0,
        color: c.text,
        height: leading < 1.4 ? 1.4 : leading,
        letterSpacing: -0.05,
      ),
    );
  }

  /// Dark typography — mono text matches the original `0xFFE6E6E6`.
  static final AppTypography dark =
      AppTypography.fromColors(AppColors.dark, monoColor: const Color(0xFFE6E6E6));

  /// Light typography — mono text is a near-black for contrast on white.
  static final AppTypography light =
      AppTypography.fromColors(AppColors.light, monoColor: const Color(0xFF1A1A1A));

  @override
  AppTypography copyWith({
    TextStyle? mono,
    TextStyle? monoSmall,
    TextStyle? sansBody,
    TextStyle? assistantBody,
  }) {
    return AppTypography(
      mono: mono ?? this.mono,
      monoSmall: monoSmall ?? this.monoSmall,
      sansBody: sansBody ?? this.sansBody,
      assistantBody: assistantBody ?? this.assistantBody,
    );
  }

  @override
  AppTypography lerp(ThemeExtension<AppTypography>? other, double t) {
    if (other is! AppTypography) return this;
    return AppTypography(
      mono: TextStyle.lerp(mono, other.mono, t)!,
      monoSmall: TextStyle.lerp(monoSmall, other.monoSmall, t)!,
      sansBody: TextStyle.lerp(sansBody, other.sansBody, t)!,
      assistantBody: TextStyle.lerp(assistantBody, other.assistantBody, t)!,
    );
  }
}
