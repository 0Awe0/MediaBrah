import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/cassette_theme.dart';
import '../../widgets/navigation/cassette_navigation.dart';
import '../downloads/link_intake.dart';
import '../player/now_playing_bar.dart';

/// Responsive shell: a floating bottom bar on phones, a slim cream rail on
/// Windows and other wide layouts.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const double wideBreakpoint = 900;

  void _goBranch(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final isWide = MediaQuery.sizeOf(context).width >= wideBreakpoint;

    return Scaffold(
      backgroundColor: c.background,
      body: LinkIntake(
        child: isWide
            ? Row(
                children: [
                  CassetteNavRail(
                    currentIndex: navigationShell.currentIndex,
                    onSelected: _goBranch,
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(child: navigationShell),
                        const NowPlayingBar(bottomSafeArea: true),
                      ],
                    ),
                  ),
                ],
              )
            : navigationShell,
      ),
      bottomNavigationBar: isWide
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const NowPlayingBar(),
                CassetteBottomNav(
                  currentIndex: navigationShell.currentIndex,
                  onSelected: _goBranch,
                ),
              ],
            ),
    );
  }
}
