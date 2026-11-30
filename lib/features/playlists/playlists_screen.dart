import 'package:material_ui/material_ui.dart';

import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/section_header.dart';

class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return PageLayout(
      children: [
        const PageHeader(title: 'Playlists', subtitle: 'Mixtape shelf'),
        const SizedBox(height: CassetteSpace.lg),
        const SectionHeader(label: 'Your mixtapes'),
        const SizedBox(height: CassetteSpace.md),
        EmptyStateCard(
          icon: Icons.queue_music_rounded,
          iconColor: c.mustard,
          title: 'Mixtape shelf is empty',
          message: 'Group tapes into playlists and give each one a label.',
          actionLabel: 'Create playlist',
          onAction: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Playlists land in Step 6.')),
            );
          },
        ),
        const SizedBox(height: CassetteSpace.lg),
        CassettePanel(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.auto_awesome_rounded, color: c.inkMuted, size: 20),
              const SizedBox(width: CassetteSpace.sm),
              Expanded(
                child: Text(
                  'Smart playlists — Recently added, Most played and Favorites — '
                  'will keep themselves tidy.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
