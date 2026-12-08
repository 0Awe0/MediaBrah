import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_theme.dart';
import '../core/theme/cassette_tokens.dart';
import '../core/theme/cassette_typography.dart';

/// A consistent, width-capped scroll page used by every tab. Keeps the
/// Windows window from stretching content across the whole monitor.
class PageLayout extends StatelessWidget {
  const PageLayout({
    super.key,
    required this.children,
    this.maxWidth = CassetteSizes.contentMaxWidth,
    this.padding = const EdgeInsets.fromLTRB(
      CassetteSpace.lg,
      CassetteSpace.md,
      CassetteSpace.lg,
      CassetteSpace.xxl,
    ),
  }) : sliverBuilder = null,
       physics = null;

  const PageLayout.slivers({
    super.key,
    required this.sliverBuilder,
    this.physics,
    this.maxWidth = CassetteSizes.contentMaxWidth,
    this.padding = const EdgeInsets.fromLTRB(
      CassetteSpace.lg,
      CassetteSpace.md,
      CassetteSpace.lg,
      CassetteSpace.xxl,
    ),
  }) : children = const [];

  final List<Widget> children;
  final List<Widget> Function(double contentWidth)? sliverBuilder;
  final ScrollPhysics? physics;
  final double maxWidth;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: sliverBuilder == null
              ? ListView(padding: padding, children: children)
              : LayoutBuilder(
                  builder: (context, constraints) => CustomScrollView(
                    physics: physics,
                    slivers: [
                      SliverPadding(
                        padding: padding,
                        sliver: SliverMainAxisGroup(
                          slivers: sliverBuilder!(
                            (constraints.maxWidth - padding.horizontal).clamp(
                              0.0,
                              maxWidth,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// Page title with an optional monospace kicker and trailing action.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.displaySmall
                    ?.copyWith(color: c.ink, letterSpacing: -0.4),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: CassetteSpace.xxs),
                Text(
                  subtitle!.toUpperCase(),
                  style: CassetteTypography.tapeLabel(
                    size: 9.5,
                    color: c.inkMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: CassetteSpace.md),
          trailing!,
        ],
      ],
    );
  }
}

/// A bordered cream panel used to group settings and info rows.
class CassettePanel extends StatelessWidget {
  const CassettePanel({
    super.key,
    required this.child,
    this.padding,
    this.borderColor,
    this.borderWidth = CassetteStroke.regular,
  });

  final Widget child;
  final EdgeInsets? padding;

  /// Overrides the outline colour, used to highlight a selected card.
  final Color? borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    // A Material (rather than a decorated box) so nested ListTiles paint
    // their ink splashes on this panel instead of the scaffold behind it.
    return Material(
      color: c.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CassetteRadii.lg),
        side: BorderSide(color: borderColor ?? c.outline, width: borderWidth),
      ),
      child: Padding(
        padding: padding ?? const EdgeInsets.all(CassetteSpace.md),
        child: child,
      ),
    );
  }
}
