import 'package:material_ui/material_ui.dart';

import '../core/models/media_item.dart';
import '../core/theme/cassette_theme.dart';
import '../core/theme/cassette_tokens.dart';
import '../core/theme/cassette_typography.dart';
import '../core/util/formatters.dart';
import 'mascot_badge.dart';
import 'page_layout.dart';
import 'spinning_reel.dart';
import 'tape_progress_bar.dart';

/// A large, drawn cassette body used by the wide desktop player. When [item]
/// is null the label and reels are left blank so the deck reads as an idle
/// machine rather than an error.
class CassetteDeckVisual extends StatelessWidget {
  const CassetteDeckVisual({super.key, this.item, this.spinning = false});

  final MediaItem? item;
  final bool spinning;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final isVideo = item?.kind == MediaKind.video;
    final shell = isVideo ? c.teal : c.accentBright;
    final ink = isVideo ? c.tapeWindow : c.onAccent;

    return Semantics(
      label: item == null
          ? 'Idle cassette deck'
          : 'Cassette for ${item!.title}',
      child: Container(
        decoration: BoxDecoration(
          color: shell,
          borderRadius: BorderRadius.circular(CassetteRadii.xl),
          border: Border.all(color: c.outline, width: CassetteStroke.regular),
          boxShadow: cassetteShadow(c.shadow, offset: const Offset(0, 4)),
        ),
        padding: const EdgeInsets.all(CassetteSpace.md),
        child: Column(
          children: [
            // Tape label.
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 58),
              padding: const EdgeInsets.symmetric(
                horizontal: CassetteSpace.sm,
                vertical: CassetteSpace.xs + 2,
              ),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(CassetteRadii.sm),
                border: Border.all(
                  color: c.outline,
                  width: CassetteStroke.regular,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 30,
                    decoration: BoxDecoration(
                      color: c.mustard,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: c.outline,
                        width: CassetteStroke.hairline,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'A',
                      style: CassetteTypography.monoStyle(
                        size: 13,
                        weight: FontWeight.w700,
                        color: c.tapeWindow,
                      ),
                    ),
                  ),
                  const SizedBox(width: CassetteSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          item?.title ?? 'NO TAPE LOADED',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: c.ink,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item == null
                              ? 'PICK SOMETHING FROM THE SHELF'
                              : [
                                  item!.format.toUpperCase(),
                                  if (item!.channel != null)
                                    item!.channel!.toUpperCase(),
                                ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CassetteTypography.monoStyle(
                            size: 9,
                            color: c.inkMuted,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: CassetteSpace.md),
            // Tape window with the two reels.
            Container(
              height: 108,
              decoration: BoxDecoration(
                color: c.tapeWindow,
                borderRadius: BorderRadius.circular(CassetteRadii.md),
                border: Border.all(
                  color: c.outline,
                  width: CassetteStroke.regular,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: 24,
                    right: 24,
                    child: Container(
                      height: 12,
                      decoration: BoxDecoration(
                        color: shell.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _ReelWell(
                        spinning: spinning,
                        color: ink,
                        size: CassetteSizes.reelLarge,
                      ),
                      _ReelWell(
                        spinning: spinning,
                        color: ink,
                        size: CassetteSizes.reelLarge,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: CassetteSpace.sm),
            // Bottom deck detail.
            Row(
              children: [
                _Screw(color: ink),
                const SizedBox(width: CassetteSpace.xs),
                _Screw(color: ink),
                const Spacer(),
                Text(
                  item == null
                      ? 'STOP'
                      : 'SIDE A · ${formatDuration(item!.durationSeconds == null ? null : Duration(seconds: item!.durationSeconds!))}',
                  style: CassetteTypography.monoStyle(
                    size: 8.5,
                    weight: FontWeight.w700,
                    color: ink.withValues(alpha: 0.75),
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReelWell extends StatelessWidget {
  const _ReelWell({
    required this.spinning,
    required this.color,
    required this.size,
  });

  final bool spinning;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    return Container(
      width: size + 12,
      height: size + 12,
      decoration: BoxDecoration(
        color: c.surface,
        shape: BoxShape.circle,
        border: Border.all(color: c.outline, width: CassetteStroke.regular),
      ),
      alignment: Alignment.center,
      child: SpinningReel(spinning: spinning, size: size, color: color),
    );
  }
}

class _Screw extends StatelessWidget {
  const _Screw({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.45),
        shape: BoxShape.circle,
      ),
    );
  }
}

/// The wide desktop "big cassette player" that sits to the right of the
/// library shelf. It shows the selected tape and hands playback back to the
/// normal full-screen player so both platforms share one playback path.
class BigCassettePlayer extends StatelessWidget {
  const BigCassettePlayer({
    super.key,
    required this.item,
    required this.onPlay,
    this.onToggleFavorite,
    this.spinning = false,
    this.playing = false,
    this.hint,
  });

  final MediaItem? item;
  final VoidCallback? onPlay;
  final VoidCallback? onToggleFavorite;
  final bool spinning;
  final bool playing;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    if (item == null) {
      return CassettePanel(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'ON THE DECK',
              style: CassetteTypography.tapeLabel(size: 9.5, color: c.inkMuted),
            ),
            const SizedBox(height: CassetteSpace.lg),
            const MascotBadge(size: 84, mood: MascotMood.sleepy),
            const SizedBox(height: CassetteSpace.md),
            Text(
              'Nothing cued up',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: CassetteSpace.xs),
            Text(
              hint ?? 'Pick a tape from the shelf and it will drop in here.',
              textAlign: TextAlign.center,
              style: CassetteTypography.monoStyle(
                size: 10.5,
                color: c.inkMuted,
              ),
            ),
            const SizedBox(height: CassetteSpace.md),
            const CassetteDeckVisual(),
          ],
        ),
      );
    }

    final media = item!;
    final progress = (media.durationSeconds ?? 0) > 0
        ? (media.positionSeconds / media.durationSeconds!).clamp(0.0, 1.0)
        : 0.0;

    return CassettePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                'ON THE DECK',
                style: CassetteTypography.tapeLabel(
                  size: 9.5,
                  color: c.inkMuted,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: CassetteSpace.sm,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: media.kind == MediaKind.video ? c.teal : c.accent,
                  borderRadius: BorderRadius.circular(CassetteRadii.pill),
                  border: Border.all(
                    color: c.outline,
                    width: CassetteStroke.hairline,
                  ),
                ),
                child: Text(
                  media.kind == MediaKind.video ? 'VIDEO' : 'AUDIO',
                  style: CassetteTypography.monoStyle(
                    size: 8.5,
                    weight: FontWeight.w700,
                    color: c.tapeWindow,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: CassetteSpace.md),
          CassetteDeckVisual(item: media, spinning: spinning),
          const SizedBox(height: CassetteSpace.md),
          Text(
            media.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: CassetteSpace.xxs),
          Text(
            [
              media.format.toUpperCase(),
              formatDuration(
                media.durationSeconds == null
                    ? null
                    : Duration(seconds: media.durationSeconds!),
              ),
              if (media.channel != null) media.channel!,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CassetteTypography.monoStyle(size: 10, color: c.inkMuted),
          ),
          if (progress > 0) ...[
            const SizedBox(height: CassetteSpace.sm),
            TapeProgressBar(value: progress, height: 5),
          ],
          const SizedBox(height: CassetteSpace.md),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onPlay,
                  icon: Icon(
                    playing
                        ? Icons.pause_rounded
                        : media.kind == MediaKind.video
                        ? Icons.play_arrow_rounded
                        : Icons.headphones_rounded,
                  ),
                  label: Text(
                    playing
                        ? 'Pause tape'
                        : media.kind == MediaKind.video
                        ? 'Play video'
                        : 'Play tape',
                  ),
                ),
              ),
              const SizedBox(width: CassetteSpace.xs),
              IconButton(
                tooltip: media.isFavorite
                    ? 'Remove from favorites'
                    : 'Add to favorites',
                onPressed: onToggleFavorite,
                icon: Icon(
                  media.isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: media.isFavorite ? c.accent : c.inkMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
