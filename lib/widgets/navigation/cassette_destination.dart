import 'package:material_ui/material_ui.dart';

/// One entry in the app's navigation, shared by the phone bottom bar and the
/// Windows rail so both platforms stay in sync.
@immutable
class CassetteDestination {
  const CassetteDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.path,
    required this.semanticLabel,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String path;
  final String semanticLabel;
}

const List<CassetteDestination> kCassetteDestinations = <CassetteDestination>[
  CassetteDestination(
    label: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    path: '/home',
    semanticLabel: 'Home',
  ),
  CassetteDestination(
    label: 'Downloads',
    icon: Icons.download_outlined,
    selectedIcon: Icons.download_rounded,
    path: '/downloads',
    semanticLabel: 'Downloads',
  ),
  CassetteDestination(
    label: 'Library',
    icon: Icons.video_library_outlined,
    selectedIcon: Icons.video_library_rounded,
    path: '/library',
    semanticLabel: 'Library',
  ),
  CassetteDestination(
    label: 'Playlists',
    icon: Icons.queue_music_outlined,
    selectedIcon: Icons.queue_music_rounded,
    path: '/playlists',
    semanticLabel: 'Playlists',
  ),
  CassetteDestination(
    label: 'Settings',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
    path: '/settings',
    semanticLabel: 'Settings',
  ),
];
