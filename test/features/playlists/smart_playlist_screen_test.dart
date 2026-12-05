import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/features/library/library_provider.dart';
import 'package:mediabrah/features/player/music_player_screen.dart';
import 'package:mediabrah/features/player/video_player_screen.dart';
import 'package:mediabrah/features/playlists/playlist_provider.dart';
import 'package:mediabrah/features/playlists/smart_playlist_screen.dart';

class _Library extends LibraryNotifier {
  String? played;
  void onlyVideo() => state = state.copyWith(
    items: state.items.where((item) => item.kind == MediaKind.video).toList(),
  );
  void clear() => state = state.copyWith(items: []);
  @override
  LibraryState build() => LibraryState(
    items: [
      for (final id in ['a', 'b', 'video', 'private'])
        MediaItem(
          id: id,
          title: id,
          localPath: '$id.mp4',
          kind: id == 'video' ? MediaKind.video : MediaKind.audio,
          format: 'mp4',
          createdAt: DateTime(2026),
          isFavorite: true,
          isPrivate: id == 'private',
        ),
    ],
  );
  @override
  Future<void> markPlayed(String id) async => played = id;
}

class _Playlists extends PlaylistNotifier {
  @override
  PlaylistState build() => const PlaylistState();
}

class _Routes extends NavigatorObserver {
  Route<dynamic>? latest;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    latest = route;
  }
}

void main() {
  testWidgets(
    'audio rows and play-all route an audio-only queue; video opens video',
    (tester) async {
      final library = _Library();
      final routes = _Routes();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryProvider.overrideWith(() => library),
            playlistProvider.overrideWith(_Playlists.new),
          ],
          child: MaterialApp(
            navigatorObservers: [routes],
            home: const SmartPlaylistScreen(mixtape: SmartMixtape.favorites),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('private'), findsNothing);
      final context = tester.element(find.byType(SmartPlaylistScreen));
      for (final target in ['b', 'Play audio (2)', 'video']) {
        await tester.tap(find.text(target));
        // Inspect the route before mounting native playback plugins.
        final route = routes.latest! as MaterialPageRoute;
        final screen = route.builder(context);
        if (target == 'video') {
          expect(screen, isA<VideoPlayerScreen>());
          expect((screen as VideoPlayerScreen).item.id, 'video');
        } else {
          final player = screen as MusicPlayerScreen;
          expect(player.item.id, target == 'b' ? 'b' : 'a');
          expect(player.queue!.map((item) => item.id), ['a', 'b']);
        }
        expect(library.played, target == 'Play audio (2)' ? 'a' : target);
        Navigator.of(context).pop();
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets('open smart list updates when the vault relocks', (tester) async {
    final library = _Library();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryProvider.overrideWith(() => library),
          playlistProvider.overrideWith(_Playlists.new),
        ],
        child: const MaterialApp(
          home: SmartPlaylistScreen(mixtape: SmartMixtape.favorites),
        ),
      ),
    );
    library.unlockVault();
    await tester.pumpAndSettle();
    expect(find.text('private'), findsOneWidget);
    library.lockVault();
    await tester.pumpAndSettle();
    expect(find.text('private'), findsNothing);
    expect(find.text('Play audio (2)'), findsOneWidget);
    library.onlyVideo();
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    library.clear();
    await tester.pumpAndSettle();
    expect(find.text('No tapes here yet.'), findsOneWidget);
  });
}
