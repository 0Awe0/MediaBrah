import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/models/audio_tags.dart';
import 'package:mediabrah/core/player/deck_playback.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/core/storage/library_repository.dart';
import 'package:mediabrah/features/library/library_provider.dart';
import 'package:mediabrah/features/library/library_screen.dart';
import 'package:mediabrah/widgets/cassette_deck.dart';
import 'package:mediabrah/widgets/media_thumbnail.dart';

class _FakeDeck extends DeckPlayback {
  MediaItem? _current;
  bool _playing = false;
  final Duration _position = const Duration(seconds: 5);

  @override
  MediaItem? get current => _current;

  @override
  bool get playing => _playing;

  @override
  Duration get position => _position;

  @override
  Duration? get duration => const Duration(seconds: 120);

  @override
  Future<void> playItem(MediaItem item) async {
    _current = item;
    _playing = true;
    notifyListeners();
  }

  @override
  Future<void> toggle() async {
    _playing = !_playing;
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    _current = null;
    _playing = false;
    notifyListeners();
  }
}

class _FakeRepo implements LibraryRepository {
  List<MediaItem> items;

  _FakeRepo(this.items);

  @override
  Future<List<MediaItem>> loadAll() async => List<MediaItem>.of(items);

  @override
  List<MediaItem> loadAllSync() => List<MediaItem>.of(items);

  @override
  Future<void> saveAll(List<MediaItem> items) async {}

  @override
  Future<MediaItem?> findById(String id) async =>
      items.firstWhere((e) => e.id == id);

  @override
  Future<void> upsert(MediaItem item) async {}

  @override
  Future<bool> update(
    String id,
    MediaItem Function(MediaItem) transform,
  ) async {
    final index = items.indexWhere((item) => item.id == id);
    if (index < 0) return false;
    final previous = items[index];
    final next = transform(previous);
    if (identical(next, previous)) return false;
    items[index] = next;
    return true;
  }

  @override
  Future<void> delete(String id) async {}

  @override
  Future<void> setFavorite(String id, bool value) async {}

  @override
  Future<void> setPrivate(String id, bool value) async {}

  @override
  Future<void> updateProgress(String id, int positionSeconds) async {}

  @override
  Future<void> markPlayed(String id) async {}
}

void main() {
  for (final (label, width) in [('phone', 360.0), ('wide', 1400.0)]) {
    testWidgets('a large $label shelf only builds items near the viewport', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = _FakeRepo([
        for (var i = 0; i < 500; i++)
          MediaItem(
            id: 'song-$i',
            title: 'Song $i',
            localPath: 'song-$i.mp3',
            kind: MediaKind.audio,
            format: 'mp3',
            channel: 'Performer $i',
            createdAt: DateTime(2026).subtract(Duration(minutes: i)),
          ),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [libraryRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: CassetteTheme.light(),
            home: const Scaffold(body: LibraryScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('MUSIC'));
      await tester.pumpAndSettle();
      expect(find.text('Song 0'), findsWidgets);
      expect(find.text('Song 499'), findsNothing);
      expect(find.text('Performer 499'), findsNothing);
      expect(find.byType(MediaThumbnail).evaluate().length, lessThan(20));

      await tester.tap(find.byTooltip('List view'));
      await tester.pumpAndSettle();
      expect(find.byType(MediaThumbnail).evaluate().length, lessThan(30));
      expect(find.byType(SliverFixedExtentList), findsOneWidget);
      final scrollable = find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      if (label == 'phone') {
        final drag = await tester.startGesture(
          tester.getCenter(find.text('Song 0')),
        );
        await drag.moveBy(const Offset(0, -160));
        await tester.pump();
        expect(
          Scrollable.recommendDeferredLoadingForContext(
            tester.element(find.byType(MediaThumbnail).first),
          ),
          isTrue,
        );
        await drag.up();
        await tester.pumpAndSettle();
        expect(
          Scrollable.recommendDeferredLoadingForContext(
            tester.element(find.byType(MediaThumbnail).first),
          ),
          isFalse,
        );
      }
      await tester.scrollUntilVisible(
        find.text('Song 22'),
        260,
        scrollable: scrollable,
      );
      expect(find.text('Song 22'), findsOneWidget);
      expect(find.byType(MediaThumbnail).evaluate().length, lessThan(30));
      final position = tester.state<ScrollableState>(scrollable).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.text('Song 499').hitTestable(), findsOneWidget);
      expect(find.byType(MediaThumbnail).evaluate().length, lessThan(30));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('long artist names fit the Library filter on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 750);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final artist = List.filled(
      12,
      'Extraordinarily Long Contributing Artist',
    ).join(' / ');
    final repo = _FakeRepo([
      MediaItem(
        id: 'audio',
        title: 'A song',
        localPath: 'song.mp3',
        kind: MediaKind.audio,
        format: 'mp3',
        createdAt: DateTime(2026),
        audioTags: AudioTags(artist: artist),
      ),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: CassetteTheme.light(),
          home: const Scaffold(body: LibraryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('MUSIC'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All artists / channels'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(artist).last);
    await tester.pumpAndSettle();
    expect(find.text('A song'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LibraryScreen renders saved video and music items', (
    tester,
  ) async {
    final repo = _FakeRepo([
      MediaItem(
        id: 'v1',
        title: 'Cool Video',
        localPath: r'C:\media\Cool Video.mp4',
        kind: MediaKind.video,
        format: 'mp4',
        createdAt: DateTime(2026),
        sourceUrl: 'https://youtu.be/v1',
        channel: 'Someone',
      ),
      MediaItem(
        id: 'a1',
        title: 'raw-filename',
        audioTags: const AudioTags(
          title: 'Cool Song',
          artist: 'Song Artist',
          album: 'Album Metadata',
        ),
        localPath: r'C:\media\Cool Song.mp3',
        kind: MediaKind.audio,
        format: 'mp3',
        createdAt: DateTime(2026),
        sourceUrl: 'https://youtu.be/a1',
        channel: 'Someone',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: CassetteTheme.light(),
          home: const Scaffold(body: LibraryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Videos tab (default) renders saved video items.
    expect(find.text('Cool Video'), findsOneWidget);

    // Switch to the Music tab and confirm saved audio items render too.
    await tester.tap(find.text('MUSIC'));
    await tester.pumpAndSettle();
    expect(find.text('Cool Song'), findsOneWidget);
    expect(find.textContaining('Song Artist · MP3'), findsOneWidget);
    expect(find.text('raw-filename'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Album Metadata');
    await tester.pumpAndSettle();
    expect(find.text('Cool Song'), findsOneWidget);
  });

  testWidgets('private tapes stay off the shelf until the vault unlocks', (
    tester,
  ) async {
    final repo = _FakeRepo([
      MediaItem(
        id: 'v1',
        title: 'Shelf Tape',
        localPath: r'C:\media\Shelf Tape.mp4',
        kind: MediaKind.video,
        format: 'mp4',
        createdAt: DateTime(2026),
      ),
      MediaItem(
        id: 'v2',
        title: 'Secret Tape',
        localPath: r'C:\media\Secret Tape.mp4',
        kind: MediaKind.video,
        format: 'mp4',
        createdAt: DateTime(2026),
        isPrivate: true,
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: CassetteTheme.light(),
          home: const Scaffold(body: LibraryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shelf Tape'), findsOneWidget);
    expect(find.text('Secret Tape'), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(LibraryScreen)),
    );
    container.read(libraryProvider.notifier).unlockVault();
    await tester.pumpAndSettle();
    expect(find.text('Secret Tape'), findsOneWidget);

    container.read(libraryProvider.notifier).lockVault();
    await tester.pumpAndSettle();
    expect(find.text('Secret Tape'), findsNothing);
    expect(find.text('Shelf Tape'), findsOneWidget);
  });

  testWidgets('wide library shows the shelf with the big cassette deck', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = _FakeRepo([
      MediaItem(
        id: 'v1',
        title: 'Shelf Tape',
        localPath: r'C:\media\Shelf Tape.mp4',
        kind: MediaKind.video,
        format: 'mp4',
        createdAt: DateTime(2026),
        durationSeconds: 125,
      ),
      MediaItem(
        id: 'v2',
        title: 'Second Tape',
        localPath: r'C:\media\Second Tape.mp4',
        kind: MediaKind.video,
        format: 'mp4',
        createdAt: DateTime(2025),
        durationSeconds: 60,
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: CassetteTheme.light(),
          home: const Scaffold(body: LibraryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The deck sits beside the shelf on a wide window.
    expect(find.byType(BigCassettePlayer), findsOneWidget);
    expect(find.text('ON THE DECK'), findsOneWidget);
    expect(
      find.text('Pick a tape — it drops onto the deck on the right.'),
      findsOneWidget,
    );

    // A single tap only cues the tape in the deck instead of opening a player.
    await tester.tap(find.text('Second Tape'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<BigCassettePlayer>(find.byType(BigCassettePlayer)).item?.id,
      'v2',
    );
    expect(find.text('ON DECK'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide library plays audio in the embedded deck', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = _FakeRepo([
      MediaItem(
        id: 'a1',
        title: 'Embedded Song',
        localPath: r'C:\media\Embedded Song.mp3',
        kind: MediaKind.audio,
        format: 'mp3',
        createdAt: DateTime(2026),
        durationSeconds: 120,
        channel: 'Tape Artist',
      ),
    ]);
    final deck = _FakeDeck();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryRepositoryProvider.overrideWithValue(repo),
          deckPlaybackProvider.overrideWithValue(deck),
        ],
        child: MaterialApp(
          theme: CassetteTheme.light(),
          home: const Scaffold(body: LibraryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('MUSIC'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Embedded Song').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Play tape'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(deck.current?.id, 'a1');
    expect(find.text('NOW PLAYING'), findsOneWidget);
    expect(find.text('Pause tape'), findsOneWidget);

    await tester.tap(find.text('Pause tape'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(deck.playing, isFalse);
    expect(find.text('Play tape'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
