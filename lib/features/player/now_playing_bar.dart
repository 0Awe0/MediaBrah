import 'dart:io';

import 'package:audio_service/audio_service.dart'
    show AudioProcessingState, PlaybackState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/audio_provider.dart';
import '../../core/models/media_item.dart';
import '../../core/player/deck_playback.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../widgets/media_thumbnail.dart';
import '../../widgets/page_layout.dart';
import '../library/library_provider.dart';
import 'music_player_screen.dart';

/// Playback controls that remain available when the full player is closed.
class NowPlayingBar extends ConsumerWidget {
  const NowPlayingBar({super.key, this.bottomSafeArea = false});

  final bool bottomSafeArea;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audio = ref.watch(audioHandlerProvider);
    if (audio != null) {
      ({MediaItem? item, bool playing}) display(PlaybackState state) {
        if (state.processingState == AudioProcessingState.idle ||
            state.processingState == AudioProcessingState.error) {
          return (item: null, playing: false);
        }
        return (item: audio.currentItem, playing: state.playing);
      }

      return StreamBuilder(
        stream: audio.playbackState.map(display).distinct(),
        initialData: display(audio.playbackState.value),
        builder: (context, snapshot) {
          final state = snapshot.requireData;
          final item = state.item;
          if (item == null) return const SizedBox.shrink();
          return _card(
            item: item,
            playing: state.playing,
            onOpen: () => _open(context, audio.currentItem),
            onToggle: () => audio.player.playing ? audio.pause() : audio.play(),
          );
        },
      );
    }

    if (!Platform.isWindows) return const SizedBox.shrink();
    final deck = ref.watch(deckPlaybackProvider);
    return ListenableBuilder(
      listenable: deck,
      builder: (context, _) {
        final item = deck.current;
        if (item == null || deck.loading || deck.error != null) {
          return const SizedBox.shrink();
        }
        return _card(
          item: item,
          playing: deck.playing,
          onOpen: () => _open(context, deck.current, queue: deck.queue),
          onToggle: deck.toggle,
        );
      },
    );
  }

  void _open(BuildContext context, MediaItem? item, {List<MediaItem>? queue}) {
    if (item == null || ModalRoute.of(context)?.isCurrent == false) return;
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => MusicPlayerScreen.nowPlaying(item: item, queue: queue),
      ),
    );
  }

  Widget _card({
    required MediaItem item,
    required bool playing,
    required VoidCallback onOpen,
    required Future<void> Function() onToggle,
  }) => Consumer(
    builder: (context, ref, _) {
      final hidden = ref.watch(
        libraryProvider.select((library) {
          if (library.vaultUnlocked) return false;
          return library.items
                  .where((entry) => entry.id == item.id)
                  .firstOrNull
                  ?.isPrivate ??
              item.isPrivate;
        }),
      );
      return hidden
          ? const SizedBox.shrink()
          : _buildCard(context, item, playing, onOpen, onToggle);
    },
  );

  Widget _buildCard(
    BuildContext context,
    MediaItem item,
    bool playing,
    VoidCallback onOpen,
    Future<void> Function() onToggle,
  ) {
    final c = context.cassette;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      bottom: bottomSafeArea,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          CassetteSpace.md,
          CassetteSpace.xs,
          CassetteSpace.md,
          CassetteSpace.xs,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: CassetteSizes.contentMaxWidth,
            ),
            child: CassettePanel(
              padding: const EdgeInsets.only(right: CassetteSpace.xs),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      child: Tooltip(
                        message: 'Open Now Playing',
                        child: InkWell(
                          onTap: onOpen,
                          child: Padding(
                            padding: const EdgeInsets.all(CassetteSpace.sm),
                            child: Row(
                              children: [
                                MediaThumbnail(
                                  url: item.thumbnailUrl,
                                  filePath: item.thumbnailPath,
                                  width: 38,
                                  height: 38,
                                ),
                                const SizedBox(width: CassetteSpace.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: text.titleSmall,
                                      ),
                                      Text(
                                        [
                                          ?item.artistLabel,
                                          playing ? 'Now playing' : 'Paused',
                                        ].join(' · '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: text.bodySmall?.copyWith(
                                          color: c.inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: c.inkMuted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: playing ? 'Pause tape' : 'Play tape',
                    alignment: Alignment.center,
                    padding: EdgeInsets.zero,
                    iconSize: 28,
                    constraints: const BoxConstraints.tightFor(
                      width: CassetteSizes.touchTarget,
                      height: CassetteSizes.touchTarget,
                    ),
                    onPressed: () async {
                      try {
                        await onToggle();
                      } catch (_) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Could not play this tape.'),
                          ),
                        );
                      }
                    },
                    icon: Icon(
                      playing
                          ? Icons.pause_circle_filled_rounded
                          : Icons.play_circle_filled_rounded,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
