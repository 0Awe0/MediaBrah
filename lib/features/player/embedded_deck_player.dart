import 'package:material_ui/material_ui.dart';

import '../../core/models/media_item.dart';
import '../../core/player/deck_playback.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_typography.dart';
import '../../widgets/media_thumbnail.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/waveform_seek_bar.dart';

/// Compact now-playing panel for the wide desktop shelf. It drives the shared
/// [DeckPlayback] so audio keeps playing while the user browses the library.
class EmbeddedDeckPlayer extends StatelessWidget {
  const EmbeddedDeckPlayer({
    super.key,
    required this.controller,
    this.onExpand,
    this.onToggleFavorite,
    this.favorite,
  });

  final DeckPlaybackController controller;
  final VoidCallback? onExpand;
  final VoidCallback? onToggleFavorite;

  /// Live favorite state from the library, when the tape is still saved.
  final bool? favorite;

  String _time(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return value.inHours > 0
        ? '${value.inHours}:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return CassettePanel(
      padding: const EdgeInsets.all(12),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final item = controller.current;
          if (item == null) return const SizedBox.shrink();
          final c = context.cassette;
          final total =
              controller.duration ??
              (item.durationSeconds == null
                  ? Duration.zero
                  : Duration(seconds: item.durationSeconds!));
          final error = controller.error;
          final isFavorite = favorite ?? item.isFavorite;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    'NOW PLAYING',
                    style: CassetteTypography.tapeLabel(
                      size: 9.5,
                      color: c.inkMuted,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Open full player',
                    onPressed: onExpand,
                    icon: const Icon(Icons.open_in_full_rounded, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Stop this tape',
                    onPressed: controller.stop,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              Row(
                children: [
                  SizedBox(
                    width: 56,
                    height: 56,
                    child: MediaThumbnail(
                      url: item.thumbnailUrl,
                      filePath: item.thumbnailPath,
                      icon: item.kind == MediaKind.video
                          ? Icons.movie_rounded
                          : Icons.audiotrack_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            item.format.toUpperCase(),
                            if (item.channel != null) item.channel!,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CassetteTypography.monoStyle(
                            size: 9,
                            color: c.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (controller.loading) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(minHeight: 2),
              ],
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error,
                  style: CassetteTypography.monoStyle(
                    size: 10,
                    color: c.danger,
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => controller.playItem(item),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Try again'),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              WaveformSeekBar(
                position: controller.position,
                duration: total,
                onSeek: controller.seek,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _time(controller.position),
                    style: CassetteTypography.monoStyle(
                      size: 10,
                      color: c.inkMuted,
                    ),
                  ),
                  Text(
                    _time(total),
                    style: CassetteTypography.monoStyle(
                      size: 10,
                      color: c.inkMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Back 10 seconds',
                    onPressed: () =>
                        controller.skip(const Duration(seconds: -10)),
                    icon: const Icon(Icons.replay_10_rounded),
                  ),
                  IconButton(
                    tooltip: controller.playing ? 'Pause' : 'Play',
                    iconSize: 44,
                    color: c.accent,
                    onPressed: controller.toggle,
                    icon: Icon(
                      controller.playing
                          ? Icons.pause_circle_filled_rounded
                          : Icons.play_circle_filled_rounded,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Forward 10 seconds',
                    onPressed: () =>
                        controller.skip(const Duration(seconds: 10)),
                    icon: const Icon(Icons.forward_10_rounded),
                  ),
                  if (onToggleFavorite != null)
                    IconButton(
                      tooltip: isFavorite
                          ? 'Remove from favorites'
                          : 'Add to favorites',
                      onPressed: () => onToggleFavorite!(),
                      icon: Icon(
                        isFavorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: isFavorite ? c.accent : c.inkMuted,
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
