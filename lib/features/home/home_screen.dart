import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/models/media_item.dart';
import '../downloads/download_task.dart';
import '../../core/theme/cassette_typography.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/media_thumbnail.dart';
import '../../widgets/mascot_badge.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/section_header.dart';
import '../../widgets/speech_bubble.dart';
import '../downloads/download_flow.dart';
import '../downloads/download_presets.dart';
import '../downloads/download_queue.dart';
import '../downloads/download_task_tile.dart';
import '../../core/services/sound_service.dart';
import '../library/library_provider.dart';
import '../player/video_player_screen.dart';
import '../player/music_player_screen.dart';
import '../player/play_random_button.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.cassette;
    final queueState = ref.watch(downloadQueueProvider);
    final recent = queueState.tasks.reversed.take(3).toList(growable: false);
    final hasRunning = queueState.tasks.any(
      (task) =>
          task.status == DownloadStatus.running ||
          task.status == DownloadStatus.queued,
    );
    final hasFailed = queueState.tasks.any(
      (task) => task.status == DownloadStatus.failed,
    );
    final mood = hasRunning
        ? MascotMood.excited
        : hasFailed
        ? MascotMood.sad
        : recent.isEmpty
        ? MascotMood.thinking
        : MascotMood.happy;
    final greeting = switch (mood) {
      MascotMood.excited => 'Reels spinning — hang tight, brah!',
      MascotMood.sad => 'One tape snapped. Give it another go?',
      MascotMood.thinking => "Paste a link, I'll tape it!",
      _ => 'Welcome back — your tapes are ready.',
    };

    return PageLayout(
      children: [
        PageHeader(
          title: 'MediaBrah',
          subtitle: 'Grab it. Watch it. Jam to it.',
          trailing: Image.asset(
            'assets/icons/mediabrah.png',
            width: 52,
            height: 52,
            semanticLabel: 'MediaBrah logo',
          ),
        ),
        const SizedBox(height: CassetteSpace.lg),
        SpeechBubble(message: greeting, mood: mood),
        const SizedBox(height: CassetteSpace.md),
        const _PasteBar(),
        const PlayRandomButton(),
        const SizedBox(height: CassetteSpace.xl),
        SectionHeader(
          label: 'Recent tapes',
          trailing: recent.isEmpty
              ? null
              : TextButton(
                  onPressed: () => context.go('/downloads'),
                  child: const Text('View all'),
                ),
        ),
        const SizedBox(height: CassetteSpace.md),
        if (recent.isEmpty)
          EmptyStateCard(
            icon: Icons.album_outlined,
            title: 'No tapes yet',
            message: "Paste a link and I'll start recording.",
            actionLabel: 'Paste from clipboard',
            actionIcon: Icons.content_paste_rounded,
            onAction: () => _pasteFromClipboard(context, ref),
          )
        else
          Column(
            children: [
              for (var i = 0; i < recent.length; i++) ...[
                if (i > 0) const SizedBox(height: CassetteSpace.sm),
                DownloadTaskTile(
                  task: recent[i],
                  compact: true,
                  onTap: () => context.go('/downloads'),
                ),
              ],
            ],
          ),
        const SizedBox(height: CassetteSpace.xl),
        _RecentlyPlayedSection(),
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

  Future<void> _pasteFromClipboard(BuildContext context, WidgetRef ref) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!context.mounted) return;
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clipboard is empty, brah.')),
      );
      return;
    }
    await inspectAndDownload(context, ref, text);
  }
}

class _PasteBar extends ConsumerStatefulWidget {
  const _PasteBar();

  @override
  ConsumerState<_PasteBar> createState() => _PasteBarState();
}

class _PasteBarState extends ConsumerState<_PasteBar>
    with AutomaticKeepAliveClientMixin<_PasteBar> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;

  @override
  bool get wantKeepAlive => true;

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

  Future<void> _submit() async {
    if (_busy) return;
    final link = _controller.text.trim();
    if (link.isEmpty) {
      _say('Paste a link first, brah.');
      return;
    }

    setState(() => _busy = true);
    try {
      final queued = await inspectAndDownload(context, ref, link);
      if (mounted && queued) _controller.clear();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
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
            onPressed: _busy ? null : _paste,
            icon: const Icon(Icons.content_paste_rounded, size: 20),
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              enabled: !_busy,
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
            onPressed: _busy ? null : _submit,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: CassetteSpace.md),
            ),
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Get'),
          ),
        ],
      ),
    );
  }
}

class _RecentlyPlayedSection extends ConsumerWidget {
  const _RecentlyPlayedSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.cassette;
    final library = ref.watch(libraryProvider);
    final recent = library.recentlyPlayed.take(4).toList();
    if (recent.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          label: 'Recently played',
          trailing: TextButton(
            onPressed: () => context.go('/library'),
            child: const Text('View all'),
          ),
        ),
        const SizedBox(height: CassetteSpace.md),
        for (var i = 0; i < recent.length; i++) ...[
          if (i > 0) const SizedBox(height: CassetteSpace.sm),
          CassettePanel(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: SizedBox(
                width: 40,
                height: 40,
                child: MediaThumbnail(
                  url: recent[i].thumbnailUrl,
                  filePath: recent[i].thumbnailPath,
                  icon: recent[i].kind == MediaKind.video
                      ? Icons.movie_rounded
                      : Icons.audiotrack_rounded,
                ),
              ),
              title: Text(
                recent[i].title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                recent[i].kind == MediaKind.video ? 'Video' : 'Audio',
                style: CassetteTypography.monoStyle(
                  size: 10,
                  color: c.inkMuted,
                ),
              ),
              trailing: Icon(
                recent[i].kind == MediaKind.video
                    ? Icons.play_circle_rounded
                    : Icons.play_circle_rounded,
                color: c.accent,
              ),
              onTap: () {
                SoundService.instance.click();
                ref.read(libraryProvider.notifier).markPlayed(recent[i].id);
                final queue = ref
                    .read(libraryProvider)
                    .revealed
                    .where((entry) => entry.kind == MediaKind.audio)
                    .toList(growable: false);
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(
                    builder: (_) => recent[i].kind == MediaKind.video
                        ? VideoPlayerScreen(item: recent[i])
                        : MusicPlayerScreen(
                            item: recent[i],
                            queue: queue.isEmpty ? null : queue,
                          ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _QuickPresets extends ConsumerStatefulWidget {
  const _QuickPresets();

  @override
  ConsumerState<_QuickPresets> createState() => _QuickPresetsState();
}

class _QuickPresetsState extends ConsumerState<_QuickPresets>
    with AutomaticKeepAliveClientMixin<_QuickPresets> {
  String? _busy;

  @override
  bool get wantKeepAlive => true;

  Future<void> _use(DownloadPreset preset, String title) async {
    if (_busy != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text('Copy a link first, then tap $title.')),
      );
      return;
    }
    setState(() => _busy = preset.id);
    try {
      await inspectAndDownload(context, ref, text, initialPreset: preset);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.cassette;

    final presets =
        <
          ({
            DownloadPreset preset,
            String title,
            IconData icon,
            Color color,
            String meta,
          })
        >[
          (
            preset: DownloadPreset.videoBest,
            title: 'Best quality',
            icon: Icons.auto_awesome_rounded,
            color: c.mustard,
            meta: 'Highest res available',
          ),
          (
            preset: DownloadPreset.videoSmallest,
            title: 'Smallest size',
            icon: Icons.compress_rounded,
            color: c.teal,
            meta: 'Tiny file, still looks good',
          ),
          (
            preset: DownloadPreset.audioMp3,
            title: 'Audio only',
            icon: Icons.headphones_rounded,
            color: c.accentBright,
            meta: 'MP3 320 · saves battery',
          ),
        ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 620;
        final tiles = [
          for (final entry in presets)
            _QuickPresetTile(
              title: entry.title,
              meta: entry.meta,
              icon: entry.icon,
              color: entry.color,
              busy: _busy == entry.preset.id,
              enabled: _busy == null,
              onTap: () => _use(entry.preset, entry.title),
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

class _QuickPresetTile extends StatelessWidget {
  const _QuickPresetTile({
    required this.title,
    required this.meta,
    required this.icon,
    required this.color,
    required this.busy,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String meta;
  final IconData icon;
  final Color color;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    return CassettePanel(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(CassetteRadii.md),
        child: Padding(
          padding: const EdgeInsets.all(CassetteSpace.sm),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(CassetteRadii.xs),
                  border: Border.all(
                    color: c.outline,
                    width: CassetteStroke.regular,
                  ),
                ),
                child: busy
                    ? Padding(
                        padding: const EdgeInsets.all(8),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.tapeWindow,
                        ),
                      )
                    : Icon(icon, size: 18, color: c.tapeWindow),
              ),
              const SizedBox(width: CassetteSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleSmall),
                    Text(
                      meta,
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
      ),
    );
  }
}
