import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/links/media_link.dart';
import '../../core/theme/cassette_colors.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../core/util/formatters.dart';
import '../../widgets/media_thumbnail.dart';
import 'download_presets.dart';
import 'download_queue.dart';
import 'download_service.dart';

/// Opens the "how do you want this tape?" sheet. Returns true when a download
/// was queued.
Future<bool?> showDownloadSheet(BuildContext context, InspectedLink inspected) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => _DownloadSheet(inspected: inspected),
  );
}

class _DownloadSheet extends ConsumerStatefulWidget {
  const _DownloadSheet({required this.inspected});

  final InspectedLink inspected;

  @override
  ConsumerState<_DownloadSheet> createState() => _DownloadSheetState();
}

enum _SubtitleMode { off, english, all }

class _DownloadSheetState extends ConsumerState<_DownloadSheet> {
  late DownloadKind _kind;
  late DownloadPreset _preset;
  late bool _playlist;
  _SubtitleMode _subtitleMode = _SubtitleMode.off;
  bool _trimEnabled = false;
  final TextEditingController _trimStartController = TextEditingController();
  final TextEditingController _trimEndController = TextEditingController();

  InspectedLink get _inspected => widget.inspected;

  @override
  void dispose() {
    _trimStartController.dispose();
    _trimEndController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final audioFirst =
        _inspected.link.isAudioSource ||
        _inspected.metadata.videoFormats.isEmpty;
    _kind = audioFirst ? DownloadKind.audio : DownloadKind.video;
    _preset = audioFirst ? DownloadPreset.audioMp3 : DownloadPreset.videoBest;
    _playlist = _inspected.startsAsPlaylist;
  }

  List<DownloadPreset> get _presets => _kind == DownloadKind.video
      ? DownloadPreset.videoPresets
      : DownloadPreset.audioPresets;

  void _selectKind(DownloadKind kind) {
    if (kind == _kind) return;
    setState(() {
      _kind = kind;
      _preset = kind == DownloadKind.video
          ? DownloadPreset.videoBest
          : DownloadPreset.audioMp3;
    });
  }

  void _queue() {
    final extras = <String>[];
    switch (_subtitleMode) {
      case _SubtitleMode.off:
        break;
      case _SubtitleMode.english:
        extras.addAll(['--embed-subs', '--sub-langs', 'en,en-orig']);
      case _SubtitleMode.all:
        extras.addAll(['--embed-subs', '--sub-langs', 'all']);
    }
    if (_trimEnabled) {
      final start = _trimStartController.text.trim();
      final end = _trimEndController.text.trim();
      if (start.isNotEmpty || end.isNotEmpty) {
        extras.addAll([
          '--download-sections',
          '*${start.isEmpty ? '' : start}-${end.isEmpty ? '' : end}',
          '--force-keyframes-at-cuts',
        ]);
      }
    }

    ref
        .read(downloadQueueProvider.notifier)
        .enqueue(
          url: _inspected.link.uri,
          title: _inspected.metadata.title,
          preset: _preset,
          thumbnailUrl: _inspected.metadata.thumbnailUrl,
          channel: _inspected.metadata.channelLabel,
          duration: _inspected.metadata.duration,
          playlist: _playlist,
          extraArguments: extras,
        );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final metadata = _inspected.metadata;
    final link = _inspected.link;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Material(
          color: c.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(CassetteRadii.xl),
            ),
            side: BorderSide(color: c.outline, width: CassetteStroke.regular),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              CassetteSpace.lg,
              CassetteSpace.sm,
              CassetteSpace.lg,
              CassetteSpace.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _MediaSummary(
                  title: metadata.title,
                  channel: metadata.channelLabel,
                  host: link.displayHost,
                  duration: metadata.duration,
                  thumbnailUrl: metadata.thumbnailUrl,
                  source: link.source,
                  isLive: metadata.isLive,
                ),
                const SizedBox(height: CassetteSpace.lg),
                const Divider(height: 1),
                const SizedBox(height: CassetteSpace.lg),
                Text(
                  'SAVE AS',
                  style: CassetteTypography.tapeLabel(
                    size: 9.5,
                    color: c.inkMuted,
                  ),
                ),
                const SizedBox(height: CassetteSpace.sm),
                Row(
                  children: [
                    Expanded(
                      child: _KindButton(
                        label: 'Video',
                        icon: Icons.movie_outlined,
                        selected: _kind == DownloadKind.video,
                        onTap: () => _selectKind(DownloadKind.video),
                      ),
                    ),
                    const SizedBox(width: CassetteSpace.sm),
                    Expanded(
                      child: _KindButton(
                        label: 'Audio',
                        icon: Icons.headphones_rounded,
                        selected: _kind == DownloadKind.audio,
                        onTap: () => _selectKind(DownloadKind.audio),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: CassetteSpace.lg),
                Text(
                  'QUALITY',
                  style: CassetteTypography.tapeLabel(
                    size: 9.5,
                    color: c.inkMuted,
                  ),
                ),
                const SizedBox(height: CassetteSpace.sm),
                Wrap(
                  spacing: CassetteSpace.sm,
                  runSpacing: CassetteSpace.sm,
                  children: [
                    for (final preset in _presets)
                      ChoiceChip(
                        label: Text(preset.label),
                        selected: _preset.id == preset.id,
                        onSelected: (_) => setState(() => _preset = preset),
                        tooltip: preset.subtitle,
                      ),
                  ],
                ),
                const SizedBox(height: CassetteSpace.sm),
                Text(
                  _preset.subtitle,
                  style: CassetteTypography.monoStyle(
                    size: 10.5,
                    color: c.inkMuted,
                  ),
                ),
                const SizedBox(height: CassetteSpace.lg),
                Text(
                  'EXTRAS',
                  style: CassetteTypography.tapeLabel(
                    size: 9.5,
                    color: c.inkMuted,
                  ),
                ),
                const SizedBox(height: CassetteSpace.sm),
                Text(
                  'Subtitles',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: CassetteSpace.xs),
                Wrap(
                  spacing: CassetteSpace.sm,
                  runSpacing: CassetteSpace.sm,
                  children: [
                    for (final mode in _SubtitleMode.values)
                      ChoiceChip(
                        label: Text(_subtitleLabel(mode)),
                        selected: _subtitleMode == mode,
                        onSelected: (_) => setState(() => _subtitleMode = mode),
                      ),
                  ],
                ),
                const SizedBox(height: CassetteSpace.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _trimEnabled,
                  onChanged: (value) => setState(() => _trimEnabled = value),
                  title: const Text('Trim this tape'),
                  subtitle: const Text('Cut a section by timestamps'),
                  secondary: Icon(Icons.content_cut_rounded, color: c.inkMuted),
                ),
                if (_trimEnabled) ...[
                  const SizedBox(height: CassetteSpace.xs),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _trimStartController,
                          decoration: const InputDecoration(
                            labelText: 'Start',
                            hintText: '0:30',
                          ),
                          keyboardType: TextInputType.text,
                        ),
                      ),
                      const SizedBox(width: CassetteSpace.sm),
                      Expanded(
                        child: TextField(
                          controller: _trimEndController,
                          decoration: const InputDecoration(
                            labelText: 'End',
                            hintText: '1:30',
                          ),
                          keyboardType: TextInputType.text,
                        ),
                      ),
                    ],
                  ),
                ],
                if (link.playlistId != null) ...[
                  const SizedBox(height: CassetteSpace.md),
                  if (link.videoId != null)
                    _PlaylistToggle(
                      value: _playlist,
                      onChanged: (value) => setState(() => _playlist = value),
                      count: _inspected.playlistLength,
                    )
                  else
                    _PlaylistNote(count: _inspected.playlistLength),
                ],
                const SizedBox(height: CassetteSpace.xl),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _queue,
                        icon: const Icon(
                          Icons.fiber_manual_record_rounded,
                          size: 18,
                        ),
                        label: Text(_buttonLabel),
                      ),
                    ),
                    const SizedBox(width: CassetteSpace.sm),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String get _buttonLabel {
    if (_playlist) {
      final count = _inspected.playlistLength;
      return count > 1 ? 'Record all $count tapes' : 'Record playlist';
    }
    return 'Start recording';
  }
}

class _MediaSummary extends StatelessWidget {
  const _MediaSummary({
    required this.title,
    required this.channel,
    required this.host,
    required this.duration,
    required this.thumbnailUrl,
    required this.source,
    required this.isLive,
  });

  final String title;
  final String channel;
  final String host;
  final Duration? duration;
  final String? thumbnailUrl;
  final MediaSource source;
  final bool isLive;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MediaThumbnail(
          url: thumbnailUrl,
          width: 108,
          height: 68,
          icon: Icons.movie_outlined,
        ),
        const SizedBox(width: CassetteSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: CassetteSpace.xxs),
              Text(
                channel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: CassetteSpace.sm),
              Wrap(
                spacing: CassetteSpace.xs,
                runSpacing: CassetteSpace.xs,
                children: [
                  _Badge(
                    text: _sourceLabel(source),
                    color: _sourceColor(source, c),
                  ),
                  _Badge(text: host, color: c.surfaceAlt),
                  if (duration != null)
                    _Badge(text: formatDuration(duration), color: c.surfaceAlt),
                  if (isLive) _Badge(text: 'LIVE', color: c.mustard),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: CassetteSpace.sm,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(CassetteRadii.pill),
        border: Border.all(color: c.outline, width: CassetteStroke.hairline),
      ),
      child: Text(
        text,
        style: CassetteTypography.monoStyle(
          size: 9.5,
          weight: FontWeight.w700,
          color: c.tapeWindow,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _KindButton extends StatelessWidget {
  const _KindButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Material(
      color: selected ? c.accent : c.surfaceAlt,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CassetteRadii.sm),
        side: BorderSide(color: c.outline, width: CassetteStroke.regular),
      ),
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: selected ? c.onAccent : c.inkMuted),
              const SizedBox(width: CassetteSpace.sm),
              Text(
                label,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: selected ? c.onAccent : c.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistToggle extends StatelessWidget {
  const _PlaylistToggle({
    required this.value,
    required this.onChanged,
    required this.count,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Container(
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(CassetteRadii.sm),
        border: Border.all(color: c.outline, width: CassetteStroke.regular),
      ),
      child: SwitchListTile(
        value: value,
        onChanged: onChanged,
        dense: true,
        title: const Text('Whole playlist'),
        subtitle: Text(
          count > 1 ? '$count tapes in this set' : 'Every tape in this set',
        ),
        secondary: Icon(Icons.queue_music_rounded, color: c.inkMuted),
      ),
    );
  }
}

class _PlaylistNote extends StatelessWidget {
  const _PlaylistNote({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Container(
      padding: const EdgeInsets.all(CassetteSpace.md),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(CassetteRadii.sm),
        border: Border.all(color: c.outline, width: CassetteStroke.regular),
      ),
      child: Row(
        children: [
          Icon(Icons.queue_music_rounded, size: 20, color: c.inkMuted),
          const SizedBox(width: CassetteSpace.sm),
          Expanded(
            child: Text(
              count > 1
                  ? 'This is a playlist — all $count tapes will be recorded.'
                  : 'This is a playlist — every tape in it will be recorded.',
              style: CassetteTypography.monoStyle(size: 11, color: c.inkMuted),
            ),
          ),
        ],
      ),
    );
  }
}

String _subtitleLabel(_SubtitleMode mode) {
  return switch (mode) {
    _SubtitleMode.off => 'None',
    _SubtitleMode.english => 'English',
    _SubtitleMode.all => 'All',
  };
}

String _sourceLabel(MediaSource source) {
  return switch (source) {
    MediaSource.youtube => 'YOUTUBE',
    MediaSource.youtubeMusic => 'YT MUSIC',
    MediaSource.soundcloud => 'SOUNDCLOUD',
    MediaSource.vimeo => 'VIMEO',
    MediaSource.direct => 'DIRECT',
    MediaSource.web => 'WEB',
  };
}

Color _sourceColor(MediaSource source, CassetteColors c) {
  return switch (source) {
    MediaSource.youtube => c.blush,
    MediaSource.youtubeMusic => c.teal,
    MediaSource.soundcloud => c.mustard,
    MediaSource.vimeo => c.teal,
    MediaSource.direct => c.surfaceAlt,
    MediaSource.web => c.surfaceAlt,
  };
}
