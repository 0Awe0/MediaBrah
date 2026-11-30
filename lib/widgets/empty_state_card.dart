import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_theme.dart';
import '../core/theme/cassette_tokens.dart';
import '../core/theme/cassette_typography.dart';

/// A friendly empty-state card: a label tile, a short title, one line of
/// monospace guidance and an optional action.
class EmptyStateCard extends StatelessWidget {
  const EmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.actionIcon = Icons.link_rounded,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData actionIcon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final tile = iconColor ?? c.mustard;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: CassetteSpace.lg,
        vertical: CassetteSpace.xl,
      ),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(CassetteRadii.lg),
        border: Border.all(color: c.outline, width: CassetteStroke.regular),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: tile,
              borderRadius: BorderRadius.circular(CassetteRadii.md),
              border: Border.all(
                color: c.outline,
                width: CassetteStroke.regular,
              ),
            ),
            child: Icon(icon, size: 28, color: c.tapeWindow),
          ),
          const SizedBox(height: CassetteSpace.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: CassetteSpace.xs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: CassetteTypography.monoStyle(
              size: 11,
              color: c.inkMuted,
              letterSpacing: 0.2,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: CassetteSpace.lg),
            OutlinedButton.icon(
              onPressed: onAction,
              icon: Icon(actionIcon, size: 18),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
