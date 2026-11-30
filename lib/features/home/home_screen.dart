import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/mascot_badge.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/section_header.dart';
import '../../widgets/speech_bubble.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return PageLayout(
      children: [
        const PageHeader(
          title: 'MediaBrah',
          subtitle: 'Grab it. Watch it. Jam to it.',
          trailing: MascotBadge(size: 52),
        ),
        const SizedBox(height: CassetteSpace.lg),
        const SpeechBubble(message: "Paste a link, I'll tape it!"),
        const SizedBox(height: CassetteSpace.md),
        const _PasteBar(),
        const SizedBox(height: CassetteSpace.xl),
        const SectionHeader(label: 'Recent tapes'),
        const SizedBox(height: CassetteSpace.md),
        EmptyStateCard(
          icon: Icons.album_outlined,
          title: 'No tapes yet',
          message: "Paste a link and I'll start recording.",
          actionLabel: 'Paste from clipboard',
          actionIcon: Icons.content_paste_rounded,
          onAction: () => _pasteFromClipboard(context),
        ),
        const SizedBox(height: CassetteSpace.xl),
        const SectionHeader(label: 'Quick presets'),
        const SizedBox(height: CassetteSpace.md),
        const _QuickPresets(),
        const SizedBox(height: CassetteSpace.xl),
        CassettePanel(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c.teal,
                  borderRadius: BorderRadius.circular(CassetteRadii.xs),
                  border: Border.all(
                    color: c.outline,
                    width: CassetteStroke.regular,
                  ),
                ),
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: c.tapeWindow,
                ),
              ),
              const SizedBox(width: CassetteSpace.sm),
              Expanded(
                child: Text(
                  'MediaBrah is local-only. No account, no ads, no tracking — '
                  'just you and your tapes.',
                  style: CassetteTypography.monoStyle(
                    size: 11,
                    color: c.inkMuted,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pasteFromClipboard(BuildContext context) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!context.mounted) return;
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clipboard is empty, brah.')),
      );
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Got it: ${_shorten(text)}')));
  }
}

String _shorten(String text, {int max = 42}) {
  if (text.length <= max) return text;
  return '${text.substring(0, max)}…';
}

class _PasteBar extends StatefulWidget {
  const _PasteBar();

  @override
  State<_PasteBar> createState() => _PasteBarState();
}

class _PasteBarState extends State<_PasteBar> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      _say('Clipboard is empty, brah.');
      return;
    }
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
  }

  void _submit() {
    final link = _controller.text.trim();
    if (link.isEmpty) {
      _say('Paste a link first, brah.');
      return;
    }
    _say('Nice link! The downloader lands in Step 2.');
  }

  void _say(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Container(
      padding: const EdgeInsets.all(CassetteSpace.xs + 2),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(CassetteRadii.lg),
        border: Border.all(color: c.outline, width: CassetteStroke.regular),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Paste from clipboard',
            onPressed: _paste,
            icon: const Icon(Icons.content_paste_rounded, size: 20),
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _submit(),
              style: CassetteTypography.monoStyle(size: 12, color: c.ink),
              decoration: InputDecoration(
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'youtube.com/watch?v=…',
                hintStyle: CassetteTypography.monoStyle(
                  size: 12,
                  color: c.inkMuted,
                ),
              ),
            ),
          ),
          const SizedBox(width: CassetteSpace.xs),
          FilledButton(
            onPressed: _submit,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: CassetteSpace.md),
            ),
            child: const Text('Get'),
          ),
        ],
      ),
    );
  }
}

class _QuickPresets extends StatelessWidget {
  const _QuickPresets();

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    final presets = <({IconData icon, Color color, String title, String meta})>[
      (
        icon: Icons.auto_awesome_rounded,
        color: c.mustard,
        title: 'Best quality',
        meta: 'Highest res available',
      ),
      (
        icon: Icons.compress_rounded,
        color: c.teal,
        title: 'Smallest size',
        meta: 'Tiny file, still looks good',
      ),
      (
        icon: Icons.headphones_rounded,
        color: c.accentBright,
        title: 'Audio only',
        meta: 'MP3 320 · saves battery',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 620;
        final tiles = [
          for (final preset in presets)
            CassettePanel(
              padding: const EdgeInsets.all(CassetteSpace.sm),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: preset.color,
                      borderRadius: BorderRadius.circular(CassetteRadii.xs),
                      border: Border.all(
                        color: c.outline,
                        width: CassetteStroke.regular,
                      ),
                    ),
                    child: Icon(preset.icon, size: 18, color: c.tapeWindow),
                  ),
                  const SizedBox(width: CassetteSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          preset.title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          preset.meta,
                          style: CassetteTypography.monoStyle(
                            size: 10,
                            color: c.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ];

        if (stacked) {
          return Column(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(height: CassetteSpace.sm),
                tiles[i],
              ],
            ],
          );
        }

        return Row(
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: CassetteSpace.sm),
              Expanded(child: tiles[i]),
            ],
          ],
        );
      },
    );
  }
}
