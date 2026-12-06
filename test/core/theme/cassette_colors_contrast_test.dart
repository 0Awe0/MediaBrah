import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/theme/cassette_colors.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

/// Mirrors the dark-theme accent nudge applied in `app.dart`.
Color _darkAccent(Color accent) =>
    Color.lerp(accent, CassettePalette.creamWhite, 0.18)!;

void main() {
  group('theme contrast', () {
    test('body and muted ink clear WCAG AA in every mode', () {
      for (final colors in [
        CassetteColors.light,
        CassetteColors.dark,
        CassetteColors.amoled,
      ]) {
        expect(
          _contrast(colors.ink, colors.background),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(colors.inkMuted, colors.background),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(colors.inkMuted, colors.surface),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('accent presets keep readable ink on filled controls', () {
      for (final preset in CassettePalette.accentPresets) {
        for (final colors in [
          CassetteColors.light.withAccent(preset),
          CassetteColors.dark.withAccent(_darkAccent(preset)),
          CassetteColors.amoled.withAccent(_darkAccent(preset)),
        ]) {
          expect(
            _contrast(colors.onAccent, colors.accent),
            greaterThanOrEqualTo(4.5),
            reason: 'onAccent for preset $preset',
          );
        }
        // The checkmark on an accent swatch is a non-text icon.
        expect(
          _contrast(CassetteColors.inkOn(preset), preset),
          greaterThanOrEqualTo(3),
          reason: 'check mark for preset $preset',
        );
      }
    });

    test('default accents still read as coral, mustard and teal', () {
      final light = CassetteColors.light.withAccent(CassettePalette.coral);
      // Only a slight deepening is allowed for the brand coral.
      expect(light.accent.computeLuminance(), greaterThan(0.08));
      expect(light.accent.r, greaterThan(light.accent.b));

      final mustard = CassetteColors.light.withAccent(CassettePalette.mustard);
      expect(mustard.accent.toARGB32(), CassettePalette.mustard.toARGB32());
      expect(mustard.onAccent, CassettePalette.brownDeep);

      final teal = CassetteColors.light.withAccent(CassettePalette.teal);
      expect(teal.accent.toARGB32(), CassettePalette.teal.toARGB32());
      expect(teal.onAccent, CassettePalette.brownDeep);
    });
  });
}
