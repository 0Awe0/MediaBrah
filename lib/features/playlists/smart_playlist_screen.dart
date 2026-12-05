import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/media_item.dart';
import '../library/library_provider.dart';
import '../player/music_player_screen.dart';
import '../player/video_player_screen.dart';
import 'playlist_provider.dart';

enum SmartMixtape {
  recentlyAdded('Recently added'),
  mostPlayed('Most played'),
  favorites('Favorites');

  const SmartMixtape(this.title);
  final String title;
}

class SmartPlaylistScreen extends ConsumerWidget {
  const SmartPlaylistScreen({super.key, required this.mixtape});

  final SmartMixtape mixtape;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final playlists = ref.read(playlistProvider.notifier);
    final items = switch (mixtape) {
      SmartMixtape.recentlyAdded => playlists.recentlyAdded(library.revealed),
      SmartMixtape.mostPlayed => playlists.mostPlayed(library.revealed),
      SmartMixtape.favorites => playlists.favorites(library.revealed),
    };
    final audio = items
        .where((item) => item.kind == MediaKind.audio)
        .toList(growable: false);

    void play(MediaItem item) {
      ref.read(libraryProvider.notifier).markPlayed(item.id);
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => item.kind == MediaKind.video
              ? VideoPlayerScreen(item: item)
              : MusicPlayerScreen(item: item, queue: audio),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(mixtape.title)),
      body: items.isEmpty
          ? const Center(child: Text('No tapes here yet.'))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton.icon(
                    onPressed: audio.isEmpty ? null : () => play(audio.first),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text('Play audio (${audio.length})'),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return ListTile(
                        key: ValueKey(item.id),
                        leading: Icon(
                          item.kind == MediaKind.video
                              ? Icons.movie_rounded
                              : Icons.audiotrack_rounded,
                        ),
                        title: Text(item.title),
                        subtitle: Text(item.format.toUpperCase()),
                        trailing: IconButton(
                          tooltip: 'Play ${item.title}',
                          icon: const Icon(Icons.play_arrow_rounded),
                          onPressed: () => play(item),
                        ),
                        onTap: () => play(item),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
