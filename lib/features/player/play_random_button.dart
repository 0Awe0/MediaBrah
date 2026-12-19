import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/media_item.dart';
import '../../core/player/playback_order.dart';
import '../library/library_provider.dart';
import 'music_player_screen.dart';

/// Home uses the whole unlocked music library. The music shelf respects filters.
class PlayRandomButton extends ConsumerWidget {
  const PlayRandomButton({super.key, this.items});

  final List<MediaItem>? items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracks = items ?? ref.watch(libraryProvider).revealed;
    final audio = {
      for (final item in tracks)
        if (item.kind == MediaKind.audio) item.id: item,
    };
    if (audio.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: FilledButton.icon(
        icon: const Icon(Icons.shuffle_rounded),
        label: Text('Play random · ${audio.length}'),
        onPressed: () {
          final ids = PlaybackOrder.newPass(
            audio.keys.toList(),
            after: ref.read(libraryProvider).selectedId,
          );
          final queue = [for (final id in ids) audio[id]!];
          ref.read(libraryProvider.notifier)
            ..markPlayed(queue.first.id)
            ..select(queue.first.id);
          Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(
              builder: (_) => MusicPlayerScreen(
                item: queue.first,
                queue: queue,
                startAt: Duration.zero,
                randomMix: true,
              ),
            ),
          );
        },
      ),
    );
  }
}
