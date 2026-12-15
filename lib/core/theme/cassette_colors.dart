import 'package:material_ui/material_ui.dart';

/// Raw brand colours taken from `docs/design/mediabrah_logo.svg` and the
/// cassette/mascot mockup. These values are the source of truth; the UI
/// reads them through [CassetteColors] so light, dark and AMOLED modes can
/// remap them without touching widgets.
abstract final class CassettePalette {
  // Brand (identical in every mode).
  static const beige = Color(0xFFE9D8B4);
  static const cream = Color(0xFFF6EBD0);
  static const brown = Color(0xFF4A2F1B);
  static const brownDeep = Color(0xFF2A1D12);
  // Slightly darker than the design's muted brown so 11px labels clear WCAG AA
  // (4.63:1 on the beige canvas).
  static const brownSoft = Color(0xFF78573B);
  static const coral = Color(0xFFD9482B);
  static const coralBright = Color(0xFFFF6B4A);
  static const mustard = Color(0xFFE3A92B);
  static const teal = Color(0xFF22C7A9);
  static const creamWhite = Color(0xFFFFF4E0);
  static const blush = Color(0xFFFFB4A0);
  static const blushStrong = Color(0xFFFF9B80);

  /// The logo's navy, kept only for reference. In the app it is mapped to
  /// [brown] so the brand mark and the UI read as one system.
  static const logoInk = Color(0xFF2B2D42);

  /// Accent presets offered in Settings.
  static const accentPresets = <Color>[
    coral,
    mustard,
    teal,
    Color(0xFF7C5CD6),
    Color(0xFF3D8BD4),
    Color(0xFFE0507A),
    Color(0xFF6A9B45),
  ];
}

/// Per-mode colour set exposed as a [ThemeExtension].
@immutable
class CassetteColors extends ThemeExtension<CassetteColors> {
  const CassetteColors({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.tapeWindow,
    required this.ink,
    required this.inkMuted,
    required this.outline,
    required this.accent,
    required this.accentBright,
    required this.onAccent,
    required this.mustard,
    required this.teal,
    required this.creamWhite,
    required this.blush,
    required this.danger,
    required this.success,
    required this.warning,
    required this.shadow,
  });

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color tapeWindow;
  final Color ink;
  final Color inkMuted;
  final Color outline;
  final Color accent;
  final Color accentBright;
  final Color onAccent;
  final Color mustard;
  final Color teal;
  final Color creamWhite;
  final Color blush;
  final Color danger;
  final Color success;
  final Color warning;
  final Color shadow;

  bool get isDark => brightness == Brightness.dark;

  static const light = CassetteColors(
    brightness: Brightness.light,
    background: CassettePalette.beige,
    surface: CassettePalette.cream,
    surfaceAlt: Color(0xFFEFE0BC),
    tapeWindow: CassettePalette.brown,
    ink: CassettePalette.brown,
    inkMuted: CassettePalette.brownSoft,
    outline: CassettePalette.brown,
    accent: CassettePalette.coral,
    accentBright: CassettePalette.coralBright,
    onAccent: CassettePalette.creamWhite,
    mustard: CassettePalette.mustard,
    teal: CassettePalette.teal,
    creamWhite: CassettePalette.creamWhite,
    blush: CassettePalette.blush,
    danger: CassettePalette.coral,
    success: CassettePalette.teal,
    warning: CassettePalette.mustard,
    shadow: Color(0x334A2F1B),
  );

  static const dark = CassetteColors(
    brightness: Brightness.dark,
    background: CassettePalette.brownDeep,
    surface: Color(0xFF3A2A1B),
    surfaceAlt: Color(0xFF4A3623),
    tapeWindow: Color(0xFF1C120B),
    ink: CassettePalette.cream,
    inkMuted: Color(0xFFC7AE87),
    outline: Color(0xFFDCC7A0),
    accent: CassettePalette.coralBright,
    accentBright: Color(0xFFFF8A6A),
    onAccent: CassettePalette.brownDeep,
    mustard: CassettePalette.mustard,
    teal: CassettePalette.teal,
    creamWhite: CassettePalette.creamWhite,
    blush: CassettePalette.blushStrong,
    danger: Color(0xFFFF8A6A),
    success: CassettePalette.teal,
    warning: CassettePalette.mustard,
    shadow: Color(0x66000000),
  );

  static const amoled = CassetteColors(
    brightness: Brightness.dark,
    background: Color(0xFF000000),
    surface: Color(0xFF14100C),
    surfaceAlt: Color(0xFF1F1811),
    tapeWindow: Color(0xFF0A0705),
    ink: CassettePalette.cream,
    inkMuted: Color(0xFFBFA783),
    outline: Color(0xFFD9C49B),
    accent: CassettePalette.coralBright,
    accentBright: Color(0xFFFF8A6A),
    onAccent: CassettePalette.brownDeep,
    mustard: CassettePalette.mustard,
    teal: CassettePalette.teal,
    creamWhite: CassettePalette.creamWhite,
    blush: CassettePalette.blushStrong,
    danger: Color(0xFFFF8A6A),
    success: CassettePalette.teal,
    warning: CassettePalette.mustard,
    shadow: Color(0x99000000),
  );

  /// Minimum contrast for small text under WCAG AA.
  static const double _minTextContrast = 4.5;

  static double _contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final lighter = la > lb ? la : lb;
    final darker = la > lb ? lb : la;
    return (lighter + 0.05) / (darker + 0.05);
  }

  static Color _bestOnAccent(Color background) {
    final cream = _contrast(background, CassettePalette.creamWhite);
    final brown = _contrast(background, CassettePalette.brownDeep);
    return cream >= brown
        ? CassettePalette.creamWhite
        : CassettePalette.brownDeep;
  }

  /// The readable ink colour to place on a filled [background] swatch.
  static Color inkOn(Color background) => _bestOnAccent(background);

  /// Nudges an accent until one of the two ink colours reaches AA contrast.
  /// Coral needs only a small deepening; mustard and teal keep their hue and
  /// switch to dark ink instead.
  static Color _accessibleAccent(Color color) {
    if (_contrast(color, CassettePalette.creamWhite) >= _minTextContrast ||
        _contrast(color, CassettePalette.brownDeep) >= _minTextContrast) {
      return color;
    }
    final preferLightInk =
        _contrast(color, CassettePalette.creamWhite) >=
        _contrast(color, CassettePalette.brownDeep);
    final target = preferLightInk ? Colors.black : Colors.white;
    var adjusted = color;
    for (var i = 0; i < 40; i++) {
      adjusted = Color.lerp(adjusted, target, 0.08)!;
      if (_contrast(adjusted, CassettePalette.creamWhite) >= _minTextContrast ||
          _contrast(adjusted, CassettePalette.brownDeep) >= _minTextContrast) {
        break;
      }
    }
    return adjusted;
  }

  /// Returns a copy with a user-picked accent. The accent is adjusted only as
  /// far as needed to keep filled controls readable, and [onAccent] picks the
  /// ink that contrasts best. [accentBright] follows the same family.
  CassetteColors withAccent(Color color) {
    final accent = _accessibleAccent(color);
    return copyWith(
      accent: accent,
      accentBright: Color.lerp(accent, CassettePalette.creamWhite, 0.22)!,
      onAccent: _bestOnAccent(accent),
    );
  }

  @override
  CassetteColors copyWith({
    Brightness? brightness,
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? tapeWindow,
    Color? ink,
    Color? inkMuted,
    Color? outline,
    Color? accent,
    Color? accentBright,
    Color? onAccent,
    Color? mustard,
    Color? teal,
    Color? creamWhite,
    Color? blush,
    Color? danger,
    Color? success,
    Color? warning,
    Color? shadow,
  }) {
    return CassetteColors(
      brightness: brightness ?? this.brightness,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      tapeWindow: tapeWindow ?? this.tapeWindow,
      ink: ink ?? this.ink,
      inkMuted: inkMuted ?? this.inkMuted,
      outline: outline ?? this.outline,
      accent: accent ?? this.accent,
      accentBright: accentBright ?? this.accentBright,
      onAccent: onAccent ?? this.onAccent,
      mustard: mustard ?? this.mustard,
      teal: teal ?? this.teal,
      creamWhite: creamWhite ?? this.creamWhite,
      blush: blush ?? this.blush,
      danger: danger ?? this.danger,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      shadow: shadow ?? this.shadow,
    );
  }

  @override
  CassetteColors lerp(covariant CassetteColors? other, double t) {
    if (other == null) return this;
    return CassetteColors(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      tapeWindow: Color.lerp(tapeWindow, other.tapeWindow, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentBright: Color.lerp(accentBright, other.accentBright, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      mustard: Color.lerp(mustard, other.mustard, t)!,
      teal: Color.lerp(teal, other.teal, t)!,
      creamWhite: Color.lerp(creamWhite, other.creamWhite, t)!,
      blush: Color.lerp(blush, other.blush, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
    );
  }
}
