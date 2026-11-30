import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_theme.dart';
import '../core/theme/cassette_tokens.dart';

/// The tape-style progress bar: outlined track, flat coral fill, rounded
/// ends. Used by downloads, the player and the storage manager.
class TapeProgressBar extends StatelessWidget {
  const TapeProgressBar({
    super.key,
    required this.value,
    this.height = 10,
    this.semanticsLabel = 'Progress',
    this.trackColor,
    this.fillColor,
  });

  /// 0.0 – 1.0.
  final double value;
  final double height;
  final String semanticsLabel;
  final Color? trackColor;
  final Color? fillColor;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final clamped = value.clamp(0.0, 1.0);

    return Semantics(
      label: semanticsLabel,
      value: '${(clamped * 100).round()} percent',
      child: Container(
        width: double.infinity,
        height: height,
        decoration: BoxDecoration(
          color: trackColor ?? c.surface,
          borderRadius: BorderRadius.circular(CassetteRadii.xs),
          border: Border.all(color: c.outline, width: CassetteStroke.regular),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(CassetteRadii.xs),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: clamped,
            child: ColoredBox(color: fillColor ?? c.accent),
          ),
        ),
      ),
    );
  }
}
