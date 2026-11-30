import 'package:material_ui/material_ui.dart';

import '../../core/theme/cassette_colors.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/section_header.dart';

class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return PageLayout(
      children: [
        const PageHeader(title: 'Downloads', subtitle: 'Queue · 0 active'),
        const SizedBox(height: CassetteSpace.lg),
        const SectionHeader(label: 'Active'),
        const SizedBox(height: CassetteSpace.md),
        const EmptyStateCard(
          icon: Icons.download_rounded,
          title: 'No tapes recording',
          message: 'Queued downloads show up here with their reels spinning.',
          iconColor: CassettePalette.coral,
        ),
        const SizedBox(height: CassetteSpace.xl),
        const SectionHeader(label: 'Finished'),
        const SizedBox(height: CassetteSpace.md),
        CassettePanel(
          child: Row(
            children: [
              Icon(Icons.inventory_2_outlined, color: c.inkMuted),
              const SizedBox(width: CassetteSpace.sm),
              Expanded(
                child: Text(
                  'Finished tapes get filed into your library.',
                  style: CassetteTypography.monoStyle(
                    size: 11,
                    color: c.inkMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
