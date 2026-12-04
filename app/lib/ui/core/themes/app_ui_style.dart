/// User-adjustable typography + display-density settings (android-first
/// Material 3 redesign).
///
/// These are deliberately separate from `AppTypography` (the style *set*):
/// this file holds the *choices*, `AppTypography` turns them into concrete
/// [TextStyle]s, and `Preferences` persists them. Every enum stores by `name`
/// so a future re-ordering can never corrupt a saved value, and every
/// `fromName` falls back to the default instead of throwing.
library;

import 'package:flutter/material.dart';

/// Font family used for prose (chat replies, labels, body text).
///
/// [systemDefault] resolves to `null` for `fontFamily`, which makes the engine
/// pick the platform's own UI font (Roboto on Android) — the Material 3
/// default and what actually looks native on each OEM skin.
enum AppSansFont {
  systemDefault('System', null),
  inter('Inter', 'Inter'),
  roboto('Roboto', 'Roboto'),
  // A softer geometric sans that reads well at chat sizes.
  manrope('Manrope', 'Manrope'),
  // Material 3 pre-dates a "readable at long length" sans; Noto Sans is the
  // Android system fallback for non-Latin scripts, so it behaves predictably.
  notoSans('Noto Sans', 'Noto Sans');

  const AppSansFont(this.label, this.family);

  /// Short label for the Settings picker.
  final String label;

  /// Family name handed to `TextStyle.fontFamily`. `null` = platform default.
  final String? family;

  static AppSansFont fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return AppSansFont.systemDefault;
  }
}

/// Font family used for code, tool output and other fixed-width text.
enum AppMonoFont {
  platformMono('Platform mono', 'monospace'),
  courier('Courier', 'Courier'),
  jetBrainsMono('JetBrains Mono', 'JetBrains Mono'),
  iosevka('Iosevka', 'Iosevka'),
  sourceCodePro('Source Code Pro', 'Source Code Pro');

  const AppMonoFont(this.label, this.family);

  final String label;
  final String family;

  static AppMonoFont fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    // The app's original look (kMonoFamily == 'Courier'); keeps existing users'
    // screens identical until they choose otherwise.
    return AppMonoFont.courier;
  }
}

/// Line height (a.k.a. leading) multiplier for body text.
///
/// Android's Material guidance is ~1.4–1.6 for long-form reading; 1.35 is the
/// app's original tight setting, so [tight] keeps the old look available.
enum AppLineHeight {
  tight('Tight', 1.25),
  normal('Normal', 1.4),
  relaxed('Relaxed', 1.6),
  loose('Loose', 1.8);

  const AppLineHeight(this.label, this.factor);

  final String label;
  final double factor;

  static AppLineHeight fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return AppLineHeight.normal;
  }
}

/// Display density — how much vertical space each row uses.
///
/// Maps to [VisualDensity] so Material widgets (list tiles, buttons, chips)
/// follow it, and to a scale factor the chat list applies to its own vertical
/// padding.
enum AppDensity {
  compact('Compact', VisualDensity.compact, 0.75),
  comfortable('Default', VisualDensity.standard, 1.0),
  spacious('Spacious', VisualDensity(horizontal: 1, vertical: 2), 1.35);

  const AppDensity(this.label, this.visualDensity, this.spacingScale);

  final String label;
  final VisualDensity visualDensity;

  /// Multiplier for vertical padding/gaps in the chat surface and lists.
  final double spacingScale;

  static AppDensity fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return AppDensity.comfortable;
  }
}

/// Immutable bundle of the four choices above, so the theme builder and tests
/// pass one object instead of four positional parameters.
@immutable
class AppUiStyle {
  const AppUiStyle({
    this.sansFont = AppSansFont.systemDefault,
    this.monoFont = AppMonoFont.courier,
    this.lineHeight = AppLineHeight.normal,
    this.density = AppDensity.comfortable,
  });

  final AppSansFont sansFont;
  final AppMonoFont monoFont;
  final AppLineHeight lineHeight;
  final AppDensity density;

  /// Pre-redesign defaults (mono-forward, tight leading, comfortable rows).
  static const legacy = AppUiStyle(
    sansFont: AppSansFont.systemDefault,
    monoFont: AppMonoFont.courier,
    lineHeight: AppLineHeight.tight,
    density: AppDensity.comfortable,
  );

  AppUiStyle copyWith({
    AppSansFont? sansFont,
    AppMonoFont? monoFont,
    AppLineHeight? lineHeight,
    AppDensity? density,
  }) => AppUiStyle(
    sansFont: sansFont ?? this.sansFont,
    monoFont: monoFont ?? this.monoFont,
    lineHeight: lineHeight ?? this.lineHeight,
    density: density ?? this.density,
  );

  @override
  bool operator ==(Object other) =>
      other is AppUiStyle &&
      other.sansFont == sansFont &&
      other.monoFont == monoFont &&
      other.lineHeight == lineHeight &&
      other.density == density;

  @override
  int get hashCode => Object.hash(sansFont, monoFont, lineHeight, density);

  @override
  String toString() =>
      'AppUiStyle(${sansFont.name}, ${monoFont.name}, '
      '${lineHeight.name}, ${density.name})';
}
