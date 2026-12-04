import 'package:app/ui/core/themes/themes.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:app/data/preferences/preferences.dart';

/// "Typography" section — the Material 3 redesign's user-adjustable type.
///
/// Every control writes straight to [Preferences], which re-builds the
/// `MaterialApp` theme in place (no restart): family and line height feed
/// `AppTypography`, density feeds `VisualDensity` across Material widgets.
///
/// The preview strip at the top renders the *combination* rather than each
/// control in isolation, because the interesting failures are combos (e.g. a
/// wide mono + loose leading pushing tool output off-screen).
class TypographySection extends StatelessWidget {
  const TypographySection({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<Preferences>();
    final colors = context.colors;
    final style = prefs.uiStyle;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader('Typography'),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
          child: _Preview(style: style),
        ),
        _ChoiceRow<AppSansFont>(
          label: 'Body font',
          values: AppSansFont.values,
          selected: style.sansFont,
          labelOf: (v) => v.label,
          onSelected: prefs.setSansFont,
        ),
        _ChoiceRow<AppMonoFont>(
          label: 'Code font',
          values: AppMonoFont.values,
          selected: style.monoFont,
          labelOf: (v) => v.label,
          onSelected: prefs.setMonoFont,
        ),
        _ChoiceRow<AppLineHeight>(
          label: 'Line spacing',
          values: AppLineHeight.values,
          selected: style.lineHeight,
          labelOf: (v) => v.label,
          onSelected: prefs.setLineHeight,
        ),
        _ChoiceRow<AppDensity>(
          label: 'Density',
          values: AppDensity.values,
          selected: style.density,
          labelOf: (v) => v.label,
          onSelected: prefs.setDensity,
        ),
        const SizedBox(height: 8),
        // Density is not only a typographic choice; say so once instead of
        // cluttering each chip with a tooltip.
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
          child: Text(
            'Compact fits more messages on screen; spacious adds breathing '
            'room between rows.',
            style: context.typo.sansBody.copyWith(
              color: colors.muted,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }
}

/// Live sample of the current choices: prose in the body font, code in the
/// code font, both at the selected leading.
class _Preview extends StatelessWidget {
  final AppUiStyle style;
  const _Preview({required this.style});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typo = context.typo;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'The agent will read your files and report back.',
            style: typo.assistantBody.copyWith(fontSize: 14),
          ),
          const SizedBox(height: 6),
          Text('cargo test --workspace', style: typo.mono),
        ],
      ),
    );
  }
}

/// One labelled row of choice chips. Uses `Wrap` rather than a
/// [SegmentedButton] because five options overflow a phone at large text
/// sizes — the very setting this section controls.
class _ChoiceRow<T> extends StatelessWidget {
  final String label;
  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final Future<void> Function(T) onSelected;

  const _ChoiceRow({
    required this.label,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: context.typo.sansBody.copyWith(color: colors.text),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in values)
                ChoiceChip(
                  label: Text(labelOf(v)),
                  selected: v == selected,
                  showCheckmark: false,
                  labelStyle: context.typo.sansBody.copyWith(
                    fontSize: 12.5,
                    color: v == selected ? colors.onAccent : colors.text,
                  ),
                  selectedColor: colors.accent,
                  backgroundColor: colors.inputFill,
                  side: BorderSide(color: colors.border),
                  onSelected: (_) => onSelected(v),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String label;
  const _SectionHeader(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: context.colors.muted,
          letterSpacing: 1.4,
        ),
      ),
    );
  }
}
