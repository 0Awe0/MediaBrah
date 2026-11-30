import 'package:material_ui/material_ui.dart';

/// Typography for MediaBrah: rounded friendly Nunito for titles and body,
/// Space Mono for numbers, timestamps, formats and cassette labels.
abstract final class CassetteTypography {
  static const String sans = 'Nunito';
  static const String mono = 'SpaceMono';

  static const List<FontFeature> tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static TextTheme textTheme({required Color ink, required Color inkMuted}) {
    TextStyle sansStyle(
      double size,
      double height,
      FontWeight weight, {
      Color? color,
      double letterSpacing = 0,
    }) {
      return TextStyle(
        fontFamily: sans,
        fontSize: size,
        height: height / size,
        fontWeight: weight,
        color: color ?? ink,
        letterSpacing: letterSpacing,
      );
    }

    TextStyle monoStyle(
      double size,
      double height,
      FontWeight weight, {
      Color? color,
      double letterSpacing = 0.2,
    }) {
      return TextStyle(
        fontFamily: mono,
        fontSize: size,
        height: height / size,
        fontWeight: weight,
        color: color ?? ink,
        letterSpacing: letterSpacing,
        fontFeatures: tabular,
      );
    }

    return TextTheme(
      displayLarge: sansStyle(40, 46, FontWeight.w800, letterSpacing: -0.5),
      displayMedium: sansStyle(34, 40, FontWeight.w800, letterSpacing: -0.3),
      displaySmall: sansStyle(28, 34, FontWeight.w800),
      headlineLarge: sansStyle(26, 32, FontWeight.w800),
      headlineMedium: sansStyle(22, 28, FontWeight.w800),
      headlineSmall: sansStyle(20, 26, FontWeight.w700),
      titleLarge: sansStyle(18, 24, FontWeight.w700),
      titleMedium: sansStyle(16, 22, FontWeight.w600),
      titleSmall: sansStyle(14, 20, FontWeight.w600),
      bodyLarge: sansStyle(16, 24, FontWeight.w400),
      bodyMedium: sansStyle(14, 21, FontWeight.w400),
      bodySmall: sansStyle(12, 18, FontWeight.w400, color: inkMuted),
      labelLarge: sansStyle(14, 20, FontWeight.w700, letterSpacing: 0.1),
      labelMedium: monoStyle(12, 16, FontWeight.w400),
      labelSmall: monoStyle(11, 14, FontWeight.w400, letterSpacing: 0.3),
    );
  }

  /// A monospace style for timestamps, durations, sizes and format tags.
  static TextStyle monoStyle({
    double size = 12,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double letterSpacing = 0.2,
    TextDecoration? decoration,
  }) {
    return TextStyle(
      fontFamily: mono,
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      fontFeatures: tabular,
      decoration: decoration,
    );
  }

  /// The uppercase mini-label used on cassette shells and section headers.
  static TextStyle tapeLabel({double size = 11, Color? color}) {
    return monoStyle(
      size: size,
      weight: FontWeight.w700,
      color: color,
      letterSpacing: 1.2,
    );
  }
}

extension CassetteTextStyleX on TextStyle {
  /// Re-casts any style into the monospace family, keeping size and colour.
  TextStyle asMono({double? letterSpacing}) {
    return copyWith(
      fontFamily: CassetteTypography.mono,
      fontFeatures: CassetteTypography.tabular,
      letterSpacing: letterSpacing ?? this.letterSpacing,
    );
  }

  /// Re-casts any style into the rounded sans family.
  TextStyle asSans() {
    return copyWith(fontFamily: CassetteTypography.sans);
  }
}
