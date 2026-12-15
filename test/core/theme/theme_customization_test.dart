import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/core/theme/theme_settings.dart';

void main() {
  group('text size', () {
    test('scales the theme type while keeping the default untouched', () {
      final defaults = CassetteTheme.light();
      final large = CassetteTheme.light(textSize: CassetteTextSize.large);
      final extra = CassetteTheme.light(
        textSize: CassetteTextSize.extraLarge,
      );

      final base = defaults.textTheme.bodyMedium!.fontSize!;
      expect(large.textTheme.bodyMedium!.fontSize, greaterThan(base));
      expect(
        extra.textTheme.bodyMedium!.fontSize,
        greaterThan(large.textTheme.bodyMedium!.fontSize!),
      );
      expect(
        large.textTheme.headlineMedium!.fontSize,
        greaterThan(defaults.textTheme.headlineMedium!.fontSize!),
      );
    });

    test('compact shrinks and every step stays in order', () {
      final sizes = [
        for (final size in CassetteTextSize.values)
          CassetteTheme.dark(
            textSize: size,
          ).textTheme.bodyMedium!.fontSize!,
      ];
      for (var i = 1; i < sizes.length; i++) {
        expect(sizes[i], greaterThan(sizes[i - 1]));
      }
      expect(sizes.first, lessThan(14));
    });
  });

  group('layout density', () {
    test('compact tightens Material density and chrome', () {
      final comfortable = CassetteTheme.light();
      final compact = CassetteTheme.light(density: CassetteDensity.compact);

      expect(comfortable.visualDensity, VisualDensity.standard);
      expect(compact.visualDensity, VisualDensity.compact);
      expect(
        compact.navigationBarTheme.height,
        lessThan(comfortable.navigationBarTheme.height!),
      );
      expect(
        compact.appBarTheme.toolbarHeight,
        lessThan(comfortable.appBarTheme.toolbarHeight!),
      );
    });

    test('every mode honors the selected density', () {
      for (final theme in [
        CassetteTheme.light(density: CassetteDensity.compact),
        CassetteTheme.dark(density: CassetteDensity.compact),
        CassetteTheme.amoled(density: CassetteDensity.compact),
      ]) {
        expect(theme.visualDensity, VisualDensity.compact);
      }
    });
  });
}
