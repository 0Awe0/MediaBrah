import 'package:material_ui/material_ui.dart';

import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../core/util/app_version.dart';
import '../mascot_badge.dart';
import 'cassette_destination.dart';

/// The phone navigation: a floating cream bar with the active tab shown as a
/// coral pill, exactly like the cassette mockup.
class CassetteBottomNav extends StatelessWidget {
  const CassetteBottomNav({
    super.key,
    required this.currentIndex,
    required this.onSelected,
    this.activeDownloads = 0,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;
  final int activeDownloads;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: CassetteSpace.sm),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          CassetteSpace.md,
          0,
          CassetteSpace.md,
          CassetteSpace.xs,
        ),
        child: Container(
          padding: const EdgeInsets.all(CassetteSpace.xs + 2),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(CassetteRadii.lg),
            border: Border.all(color: c.outline, width: CassetteStroke.regular),
            boxShadow: cassetteShadow(c.shadow),
          ),
          child: Row(
            children: [
              for (var i = 0; i < kCassetteDestinations.length; i++)
                Expanded(
                  child: _BottomNavItem(
                    destination: kCassetteDestinations[i],
                    selected: i == currentIndex,
                    onTap: () => onSelected(i),
                    count: kCassetteDestinations[i].path == '/downloads'
                        ? activeDownloads
                        : 0,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
    required this.count,
  });

  final CassetteDestination destination;
  final bool selected;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Semantics(
      button: true,
      selected: selected,
      label: destination.semanticLabel,
      value: count == 0 ? null : '$count active',
      excludeSemantics: true,
      child: Tooltip(
        message: destination.label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(CassetteRadii.sm),
          child: SizedBox(
            height: 46,
            child: Center(
              child: AnimatedContainer(
                duration: CassetteMotion.reduced(context)
                    ? Duration.zero
                    : CassetteMotion.fast,
                curve: Curves.easeOut,
                width: 46,
                height: 34,
                decoration: BoxDecoration(
                  color: selected ? c.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(CassetteRadii.sm),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      selected ? destination.selectedIcon : destination.icon,
                      size: 22,
                      color: selected ? c.onAccent : c.inkMuted,
                    ),
                    if (count > 0)
                      Positioned(
                        top: -4,
                        right: 4,
                        child: _NavCountBadge(
                          key: ValueKey('nav-count-${destination.path}'),
                          count: count,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The small count that sits on the corner of the Downloads icon. It is
/// anchored to the icon rather than the tab pill so it always reads as part
/// of the tab instead of floating in the gap between destinations.
class _NavCountBadge extends StatelessWidget {
  const _NavCountBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Container(
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.ink,
        shape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.surface, width: 1.5),
      ),
      child: Text(
        count > 9 ? '9+' : '$count',
        style: CassetteTypography.monoStyle(
          size: 9,
          weight: FontWeight.w700,
          color: c.surface,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

/// The Windows navigation: a slim cream rail with the same destinations,
/// a mascot badge on top and a version stamp at the bottom.
class CassetteNavRail extends StatelessWidget {
  const CassetteNavRail({
    super.key,
    required this.currentIndex,
    required this.onSelected,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Container(
      width: CassetteSizes.navRailWidth,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          right: BorderSide(color: c.outline, width: CassetteStroke.regular),
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: CassetteSpace.md),
            const _RailBrand(),
            const SizedBox(height: CassetteSpace.lg),
            for (var i = 0; i < kCassetteDestinations.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CassetteSpace.sm,
                  vertical: CassetteSpace.xxs,
                ),
                child: _RailItem(
                  destination: kCassetteDestinations[i],
                  selected: i == currentIndex,
                  onTap: () => onSelected(i),
                ),
              ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(bottom: CassetteSpace.md),
              child: Text(
                appVersionLabel,
                style: CassetteTypography.monoStyle(
                  size: 9,
                  color: c.inkMuted,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RailBrand extends StatelessWidget {
  const _RailBrand();

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Column(
      children: [
        const MascotBadge(size: 46),
        const SizedBox(height: CassetteSpace.xs),
        Text(
          'MEDIABRAH',
          style: CassetteTypography.tapeLabel(size: 8, color: c.inkMuted),
        ),
      ],
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final CassetteDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Semantics(
      button: true,
      selected: selected,
      label: destination.semanticLabel,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CassetteRadii.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: CassetteSpace.xs),
          child: Column(
            children: [
              AnimatedContainer(
                duration: CassetteMotion.reduced(context)
                    ? Duration.zero
                    : CassetteMotion.fast,
                curve: Curves.easeOut,
                width: 46,
                height: 34,
                decoration: BoxDecoration(
                  color: selected ? c.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(CassetteRadii.sm),
                ),
                child: Icon(
                  selected ? destination.selectedIcon : destination.icon,
                  size: 22,
                  color: selected ? c.onAccent : c.inkMuted,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                destination.label.toUpperCase(),
                style: CassetteTypography.monoStyle(
                  size: 8.5,
                  weight: selected ? FontWeight.w700 : FontWeight.w400,
                  color: selected ? c.ink : c.inkMuted,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
