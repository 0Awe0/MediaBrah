import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_colors.dart';
import '../core/theme/cassette_theme.dart';
import '../core/theme/cassette_tokens.dart';

/// A row of accent swatches for the theme picker.
class AccentPicker extends StatelessWidget {
  const AccentPicker({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final Color selected;
  final ValueChanged<Color> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Wrap(
      spacing: CassetteSpace.sm,
      runSpacing: CassetteSpace.sm,
      children: [
        for (final accent in CassettePalette.accentPresets)
          _AccentDot(
            color: accent,
            name: _accentName(accent),
            selected: accent.toARGB32() == selected.toARGB32(),
            outline: c.outline,
            check: CassetteColors.inkOn(accent),
            onTap: () => onSelected(accent),
          ),
      ],
    );
  }

  static String _accentName(Color color) {
    return switch (color.toARGB32()) {
      _coral => 'Coral',
      _mustard => 'Mustard',
      _teal => 'Teal',
      _purple => 'Purple',
      _blue => 'Blue',
      _rose => 'Rose',
      _moss => 'Moss',
      _ => 'Accent',
    };
  }

  static const int _coral = 0xFFD9482B;
  static const int _mustard = 0xFFE3A92B;
  static const int _teal = 0xFF22C7A9;
  static const int _purple = 0xFF7C5CD6;
  static const int _blue = 0xFF3D8BD4;
  static const int _rose = 0xFFE0507A;
  static const int _moss = 0xFF6A9B45;
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({
    required this.color,
    required this.name,
    required this.selected,
    required this.outline,
    required this.check,
    required this.onTap,
  });

  final Color color;
  final String name;
  final bool selected;
  final Color outline;
  final Color check;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$name accent',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 48,
          height: 48,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? outline : Colors.transparent,
              width: CassetteStroke.regular,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: outline.withValues(alpha: 0.35),
                width: CassetteStroke.hairline,
              ),
            ),
            child: selected
                ? Icon(Icons.check_rounded, size: 18, color: check)
                : null,
          ),
        ),
      ),
    );
  }
}
