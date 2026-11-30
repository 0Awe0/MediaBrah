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
            selected: accent.toARGB32() == selected.toARGB32(),
            outline: c.outline,
            check: c.creamWhite,
            onTap: () => onSelected(accent),
          ),
      ],
    );
  }
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({
    required this.color,
    required this.selected,
    required this.outline,
    required this.check,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final Color outline;
  final Color check;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Accent colour',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 42,
          height: 42,
          padding: const EdgeInsets.all(3),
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
