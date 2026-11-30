import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_theme.dart';
import '../core/theme/cassette_tokens.dart';
import '../core/theme/cassette_typography.dart';

/// A monospace section label with a hairline rule and optional trailing
/// action, used across the library and settings.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.label, this.trailing});

  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Row(
      children: [
        Text(
          label.toUpperCase(),
          style: CassetteTypography.tapeLabel(color: c.inkMuted),
        ),
        const SizedBox(width: CassetteSpace.sm),
        Expanded(
          child: Container(
            height: CassetteStroke.hairline,
            color: c.outline.withValues(alpha: 0.25),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: CassetteSpace.sm),
          trailing!,
        ],
      ],
    );
  }
}
