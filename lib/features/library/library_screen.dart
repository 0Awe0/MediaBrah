import 'package:material_ui/material_ui.dart';

import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/section_header.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  static const _tabs = <String>[
    'Videos',
    'Music',
    'Playlists',
    'Downloads',
    'History',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return PageLayout(
      children: [
        const PageHeader(title: 'Library', subtitle: 'Your shelf of tapes'),
        const SizedBox(height: CassetteSpace.md),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < _tabs.length; i++) ...[
                if (i > 0) const SizedBox(width: CassetteSpace.sm),
                ChoiceChip(
                  label: Text(_tabs[i].toUpperCase()),
                  selected: i == 0,
                  onSelected: (_) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Library tabs land in Step 4.'),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: CassetteSpace.lg),
        const SectionHeader(label: 'Videos'),
        const SizedBox(height: CassetteSpace.md),
        EmptyStateCard(
          icon: Icons.video_library_rounded,
          iconColor: c.teal,
          title: 'Your shelf is empty',
          message:
              'Videos you download will line up here like tapes on a shelf.',
        ),
        const SizedBox(height: CassetteSpace.lg),
        CassettePanel(
          child: Row(
            children: [
              Icon(Icons.sort_rounded, color: c.inkMuted, size: 20),
              const SizedBox(width: CassetteSpace.sm),
              Expanded(
                child: Text(
                  'Search, sort and filters arrive with the library.',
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
