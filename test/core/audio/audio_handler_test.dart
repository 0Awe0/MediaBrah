import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart'
    show AudioServiceRepeatMode, AudioServiceShuffleMode, MediaControl;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/app.dart';
import 'package:mediabrah/core/audio/audio_handler.dart';
import 'package:mediabrah/core/audio/audio_provider.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/models/audio_tags.dart';
import 'package:mediabrah/core/player/deck_playback.dart';
import 'package:mediabrah/core/player/sleep_timer.dart';
import 'package:mediabrah/core/settings/player_preferences.dart';
import 'package:mediabrah/core/storage/library_repository.dart';
import 'package:mediabrah/features/library/library_provider.dart';
import 'package:mediabrah/features/player/music_player_screen.dart';
import 'package:mediabrah/features/player/now_playing_bar.dart';
import 'package:mediabrah/features/player/play_random_button.dart';
import 'package:mediabrah/features/playlists/save_queue_dialog.dart';

class _NativePlayer extends Fake implements AudioPlayer {
  final _sequenceEvents = StreamController<SequenceState>.broadcast(sync: true);
  final _stateEvents = StreamController<PlayerState>.broadcast(sync: true);
  int loads = 0;
  int shuffles = 0;
  List<IndexedAudioSource> _sources = [];
  List<int> _shuffleIndices = [];

  @override
  bool playing = false;
  @override
  int? currentIndex;
  @override
  ProcessingState processingState = ProcessingState.idle;
  @override
  LoopMode loopMode = LoopMode.off;
  @override
  bool shuffleModeEnabled = false;
  @override
  Duration position = Duration.zero;
  @override
  Duration get bufferedPosition => position;
  @override
  Duration get duration => const Duration(minutes: 1);
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<PlayerException> get errorStream => const Stream.empty();
  double _speed = 1;
  @override
  double get speed => _speed;
  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
  }

  @override
  List<IndexedAudioSource> get sequence => _sources;
  @override
  List<int> get effectiveIndices => shuffleModeEnabled
      ? _shuffleIndices
      : _sources.indexed.map((e) => e.$1).toList();
  @override
  SequenceState get sequenceState => SequenceState(
    sequence: _sources,
    currentIndex: currentIndex,
    shuffleIndices: _shuffleIndices,
    shuffleModeEnabled: shuffleModeEnabled,
    loopMode: loopMode,
  );
  @override
  Stream<SequenceState> get sequenceStateStream => _sequenceEvents.stream;
  @override
  Stream<PlaybackEvent> get playbackEventStream => const Stream.empty();
  @override
  Stream<PlayerState> get playerStateStream => _stateEvents.stream;
  @override
  Stream<ProcessingState> get processingStateStream => playerStateStream
      .asyncMap((state) async => state.processingState)
      .distinct();

  void _publishState() =>
      _stateEvents.add(PlayerState(playing, processingState));

  @override
  Future<Duration?> setAudioSources(
    List<AudioSource> audioSources, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
    ShuffleOrder? shuffleOrder,
  }) async {
    loads++;
    _sources = audioSources.cast<IndexedAudioSource>();
    currentIndex = initialIndex ?? 0;
    position = initialPosition ?? Duration.zero;
    processingState = ProcessingState.ready;
    _sequenceEvents.add(sequenceState);
    return const Duration(minutes: 1);
  }

  @override
  Future<void> setLoopMode(LoopMode mode) async {
    loopMode = mode;
    _sequenceEvents.add(sequenceState);
  }

  @override
  Future<void> setShuffleModeEnabled(bool enabled) async {
    shuffleModeEnabled = enabled;
    _sequenceEvents.add(sequenceState);
  }

  @override
  Future<void> removeAudioSourceAt(int index) async {
    _sources = [..._sources]..removeAt(index);
    if (index < currentIndex!) currentIndex = currentIndex! - 1;
    _sequenceEvents.add(sequenceState);
  }

  @override
  Future<void> shuffle() async {
    shuffles++;
    _shuffleIndices = [
      currentIndex!,
      for (var i = _sources.length - 1; i >= 0; i--)
        if (i != currentIndex) i,
    ];
    _sequenceEvents.add(sequenceState);
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    this.position = position ?? Duration.zero;
    currentIndex = index ?? currentIndex;
    processingState = ProcessingState.ready;
    _sequenceEvents.add(sequenceState);
    _publishState();
  }

  @override
  Future<void> play() async {
    playing = true;
    _publishState();
  }

  @override
  Future<void> pause() async {
    playing = false;
    _publishState();
  }

  void advanceOnPlatform(int index) {
    currentIndex = index;
    _sequenceEvents.add(sequenceState);
  }

  void finishOnPlatform() {
    processingState = ProcessingState.completed;
    _publishState();
  }

  @override
  Future<void> dispose() async {
    await _sequenceEvents.close();
    await _stateEvents.close();
  }
}

class _TestDeck extends DeckPlayback {
  _TestDeck(this.player);

  @override
  final _NativePlayer player;
  MediaItem? loaded;

  @override
  bool isLoaded(MediaItem item) => loaded?.id == item.id;

  @override
  Future<void> load(MediaItem item) async {
    loaded = item;
    await player.setAudioSources([AudioSource.uri(Uri.parse(item.sourceUrl!))]);
  }
}

class _MemoryRepo implements LibraryRepository {
  _MemoryRepo(this.items);

  final List<MediaItem> items;
  int updateProgressCalls = 0;

  @override
  Future<List<MediaItem>> loadAll() async => List<MediaItem>.of(items);

  @override
  List<MediaItem> loadAllSync() => List<MediaItem>.of(items);

  @override
  Future<void> saveAll(List<MediaItem> items) async {
    this.items
      ..clear()
      ..addAll(items);
  }

  @override
  Future<MediaItem?> findById(String id) async =>
      items.where((item) => item.id == id).firstOrNull;

  @override
  Future<void> upsert(MediaItem item) async {
    final index = items.indexWhere((entry) => entry.id == item.id);
    if (index >= 0) {
      items[index] = item;
    } else {
      items.add(item);
    }
  }

  @override
  Future<bool> update(
    String id,
    MediaItem Function(MediaItem) transform,
  ) async {
    final index = items.indexWhere((item) => item.id == id);
    if (index < 0) return false;
    items[index] = transform(items[index]);
    return true;
  }

  @override
  Future<void> delete(String id) async =>
      items.removeWhere((item) => item.id == id);

  @override
  Future<void> setFavorite(String id, bool value) async {}

  @override
  Future<void> setPrivate(String id, bool value) async {}

  @override
  Future<void> updateProgress(String id, int positionSeconds) async {
    updateProgressCalls++;
    await update(id, (item) => item.copyWith(positionSeconds: positionSeconds));
  }

  @override
  Future<void> markPlayed(String id) async {}
}

class _LibraryWithoutScan extends LibraryNotifier {
  @override
  Future<int> scanAndImportDownloads({bool refreshKnownFiles = true}) async =>
      0;
}

void main() {
  final tapes = [
    for (final name in ['One', 'Two', 'Three'])
      MediaItem(
        id: name,
        title: name,
        audioTags: name == 'Two'
            ? const AudioTags(
                artist: 'Track Artist',
                album: 'The Album',
                year: 2024,
                lyrics: '[00:05.00]First line\n[00:20.00]Second line',
              )
            : null,
        localPath: '',
        sourceUrl: 'https://example.com/$name.mp3',
        kind: MediaKind.audio,
        format: 'mp3',
        createdAt: DateTime(2026),
      ),
  ];

  testWidgets(
    'Play random starts unlocked music and offers the exact queue for saving',
    (tester) async {
      final player = _NativePlayer();
      addTearDown(player.dispose);
      final handler = MediaBrahAudioHandler(player: player);
      final repo = _MemoryRepo([
        ...tapes.take(2),
        tapes.last.copyWith(isPrivate: true),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioHandlerProvider.overrideWithValue(handler),
            libraryRepositoryProvider.overrideWithValue(repo),
            libraryProvider.overrideWith(_LibraryWithoutScan.new),
          ],
          child: const MaterialApp(home: Scaffold(body: PlayRandomButton())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Play random · 2'));
      await tester.pumpAndSettle();
      expect(player.playing, isTrue);
      expect(handler.playbackOrder, unorderedEquals(['One', 'Two']));
      expect(player.currentIndex, 0);
      await tester.tap(find.text('Save playlist'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SaveQueueDialog>(find.byType(SaveQueueDialog)).ids,
        handler.playbackOrder,
      );
    },
  );

  testWidgets('music player displays a downloaded language-suffixed SRT', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final temporary = Directory.systemTemp.createTempSync(
      'mediabrah-audio-srt-',
    );
    addTearDown(() => temporary.deleteSync(recursive: true));
    final path = File('${temporary.path}/song.mp3')..createSync();
    File(
      '${temporary.path}/song.en.srt',
    ).writeAsStringSync('1\n00:00:20,000 --> 00:00:25,000\nA source caption\n');
    final player = _NativePlayer();
    addTearDown(player.dispose);
    final handler = MediaBrahAudioHandler(player: player);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [audioHandlerProvider.overrideWithValue(handler)],
        child: MaterialApp(
          home: MusicPlayerScreen(
            item: tapes.first.copyWith(localPath: path.path),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    player.position = const Duration(seconds: 23);
    await tester.tap(find.byTooltip('Lyrics'));
    final caption = find.text('A source caption');
    await tester.runAsync(() async {
      for (var i = 0; i < 100 && caption.evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump(const Duration(milliseconds: 30));
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('Source subtitles'), findsOneWidget);
    expect(tester.widget<Text>(caption).style?.fontWeight, FontWeight.bold);
  });

  testWidgets('Windows repeat button loops a single song and turns off again', (
    tester,
  ) async {
    final player = _NativePlayer();
    addTearDown(player.dispose);
    final deck = _TestDeck(player);
    addTearDown(deck.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [deckPlaybackProvider.overrideWithValue(deck)],
        child: MaterialApp(home: MusicPlayerScreen(item: tapes.first)),
      ),
    );
    await tester.pumpAndSettle();

    for (final (before, after) in [
      ('Off', 'All'),
      ('All', 'One'),
      ('One', 'Off'),
    ]) {
      await tester.tap(find.byTooltip('Repeat: $before'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Repeat: $after'), findsOneWidget);
      player.position = const Duration(minutes: 1);
      player.finishOnPlatform();
      await tester.pumpAndSettle();
      expect(player.position, Duration.zero);
      expect(player.playing, after != 'Off');
    }
    expect(player.loads, 1);
  }, skip: !Platform.isWindows);

  testWidgets('Windows queue removal replaces the current audio while paused', (
    tester,
  ) async {
    final player = _NativePlayer();
    addTearDown(player.dispose);
    final deck = _TestDeck(player);
    addTearDown(deck.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [deckPlaybackProvider.overrideWithValue(deck)],
        child: MaterialApp(
          home: MusicPlayerScreen(item: tapes.first, queue: tapes),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Queue'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove from queue').first);
    await tester.pumpAndSettle();
    expect(deck.loaded?.id, 'Two');
    expect(deck.queue.map((item) => item.id), ['Two', 'Three']);
    expect(player.playing, isFalse);
    expect(player.loads, 2);
  }, skip: !Platform.isWindows);

  testWidgets('Windows shuffle plays each queued song once and stops', (
    tester,
  ) async {
    final player = _NativePlayer();
    addTearDown(player.dispose);
    final deck = _TestDeck(player);
    addTearDown(deck.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [deckPlaybackProvider.overrideWithValue(deck)],
        child: MaterialApp(
          home: MusicPlayerScreen(item: tapes.first, queue: tapes),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Enable shuffle'));
    await tester.pumpAndSettle();

    final heard = <String>[];
    for (var i = 0; i < tapes.length; i++) {
      expect(player.playing, isTrue);
      heard.add(deck.loaded!.id);
      player.finishOnPlatform();
      await tester.pumpAndSettle();
    }
    expect(heard, unorderedEquals(tapes.map((item) => item.id)));
    expect(player.loads, tapes.length);
    expect(player.playing, isFalse);
  }, skip: !Platform.isWindows);

  testWidgets('shuffle draws a new pass when repeat-all wraps', (tester) async {
    final player = _NativePlayer();
    addTearDown(player.dispose);
    final deck = _TestDeck(player);
    addTearDown(deck.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [deckPlaybackProvider.overrideWithValue(deck)],
        child: MaterialApp(
          home: MusicPlayerScreen(item: tapes.first, queue: tapes),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Enable shuffle'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Repeat: Off'));
    await tester.pumpAndSettle();

    final firstPass = <String>[];
    for (var i = 0; i < tapes.length; i++) {
      firstPass.add(deck.loaded!.id);
      player.finishOnPlatform();
      await tester.pumpAndSettle();
    }
    expect(firstPass, unorderedEquals(tapes.map((item) => item.id)));

    // The next cycle is a fresh draw: it must not replay the tape that just
    // finished and playback keeps going instead of stopping.
    expect(player.playing, isTrue);
    expect(deck.loaded!.id, isNot(firstPass.last));
  }, skip: !Platform.isWindows);

  testWidgets('a single tape still loops when shuffle was left on', (
    tester,
  ) async {
    PlayerPreferences().saveMusic(shuffle: true, repeat: 'all');
    final player = _NativePlayer();
    addTearDown(player.dispose);
    final deck = _TestDeck(player);
    addTearDown(deck.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [deckPlaybackProvider.overrideWithValue(deck)],
        child: MaterialApp(home: MusicPlayerScreen(item: tapes.first)),
      ),
    );
    await tester.pumpAndSettle();

    player.finishOnPlatform();
    await tester.pumpAndSettle();
    expect(player.playing, isTrue);
    expect(player.position, Duration.zero);
  }, skip: !Platform.isWindows);

  test(
    'background repeat cycles in order even with rapid button presses',
    () async {
      final player = _NativePlayer();
      addTearDown(player.dispose);
      final handler = MediaBrahAudioHandler(player: player);
      await handler.loadQueue(
        [tapes.first],
        initial: tapes.first,
        shuffle: false,
        repeat: LoopMode.off,
      );
      await Future.wait([handler.cycleRepeatMode(), handler.cycleRepeatMode()]);
      expect(player.loopMode, LoopMode.one);
      expect(
        handler.playbackState.value.repeatMode,
        AudioServiceRepeatMode.one,
      );
      expect(PlayerPreferences().repeat, 'one');
      await handler.cycleRepeatMode();
      expect(
        handler.playbackState.value.repeatMode,
        AudioServiceRepeatMode.none,
      );
    },
  );

  testWidgets(
    'Now Playing bar follows playback and opens a paused session in place',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final player = _NativePlayer();
      addTearDown(player.dispose);
      final handler = MediaBrahAudioHandler(player: player);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [audioHandlerProvider.overrideWithValue(handler)],
          child: const MediaBrahApp(),
        ),
      );
      await tester.pumpAndSettle();
      final open = find.byTooltip('Open Now Playing');
      expect(open, findsNothing);

      unawaited(
        handler.loadQueue(
          tapes,
          initial: tapes.first,
          shuffle: false,
          repeat: LoopMode.off,
        ),
      );
      await tester.pumpAndSettle();
      unawaited(handler.play());
      player.advanceOnPlatform(1);
      player.position = const Duration(seconds: 23);
      await tester.pumpAndSettle();
      final bar = find.byType(NowPlayingBar);
      expect(
        find.descendant(of: bar, matching: find.text('Two')),
        findsOneWidget,
      );
      expect(find.text('Track Artist · Now playing'), findsOneWidget);
      expect(handler.mediaItem.value?.album, 'The Album');
      final miniPause = find.byTooltip('Pause tape');
      final miniIcon = find.descendant(
        of: bar,
        matching: find.byIcon(Icons.pause_circle_filled_rounded),
      );
      expect(tester.getCenter(miniIcon), tester.getCenter(miniPause));

      final tile = tester.widget(open);
      handler.playbackState.add(
        handler.playbackState.value.copyWith(updatePosition: player.position),
      );
      await tester.pump();
      expect(tester.widget(open), same(tile));

      await tester.tap(find.byIcon(Icons.download_outlined));
      await tester.pumpAndSettle();
      expect(open, findsOneWidget);
      await tester.tap(find.byTooltip('Pause tape'));
      await tester.pumpAndSettle();
      expect(player.playing, isFalse);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.byType(MusicPlayerScreen), findsOneWidget);
      expect(find.text('Two'), findsOneWidget);
      expect(player.position, const Duration(seconds: 23));
      expect(player.playing, isFalse);
      expect(player.loads, 1);
      expect(handler.queue.value, hasLength(3));

      await tester.tap(find.byTooltip('Track details'));
      await tester.pumpAndSettle();
      expect(find.text('Album: The Album', findRichText: true), findsOneWidget);
      expect(find.text('Year: 2024', findRichText: true), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Lyrics'));
      await tester.pumpAndSettle();
      expect(find.text('First line'), findsOneWidget);
      final sungLine = tester.widget<Text>(find.text('Second line'));
      expect(sungLine.style?.fontWeight, FontWeight.bold);
      await tester.pageBack();
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(320, 560);
      await tester.pumpAndSettle();
      final previous = tester.getCenter(find.byTooltip('Previous tape'));
      final play = tester.getCenter(find.byTooltip('Play'));
      final next = tester.getCenter(find.byTooltip('Next tape'));
      expect(play.dx, closeTo(160, 0.01));
      expect(previous.dy, play.dy);
      expect(next.dy, play.dy);
      expect(play.dx - previous.dx, closeTo(next.dx - play.dx, 0.01));
      expect(tester.takeException(), isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Play tape'));
      await tester.pumpAndSettle();
      expect(player.playing, isTrue);
      expect(open, findsOneWidget);
      expect(find.text('No tapes recording'), findsOneWidget);

      final privateTape = tapes.first.copyWith(isPrivate: true);
      unawaited(
        handler.loadQueue(
          [privateTape],
          initial: privateTape,
          shuffle: false,
          repeat: LoopMode.off,
        ),
      );
      await tester.pumpAndSettle();
      expect(open, findsNothing);
    },
  );

  testWidgets(
    'Shuffle all changes the song and closing the screen leaves the queue',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final player = _NativePlayer();
      addTearDown(player.dispose);
      final handler = MediaBrahAudioHandler(player: player);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [audioHandlerProvider.overrideWithValue(handler)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return TextButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) =>
                            MusicPlayerScreen(item: tapes.first, queue: tapes),
                      ),
                    ),
                    child: const Text('Open player'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open player'));
      await tester.pumpAndSettle();
      expect(find.text('One'), findsOneWidget);
      await tester.tap(find.byTooltip('Queue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shuffle all'));
      await tester.pumpAndSettle();
      expect(find.text('Three'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(MusicPlayerScreen), findsNothing);

      unawaited(handler.skipToNext());
      await tester.pump();
      expect(handler.mediaItem.value?.title, 'Two');
    },
  );

  testWidgets(
    'native queue sheet follows shuffle order and plays the tapped tape',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      PlayerPreferences().saveMusic(shuffle: true, repeat: 'off');
      addTearDown(
        () => PlayerPreferences().saveMusic(shuffle: false, repeat: 'off'),
      );
      final player = _NativePlayer();
      addTearDown(player.dispose);
      final handler = MediaBrahAudioHandler(player: player);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [audioHandlerProvider.overrideWithValue(handler)],
          child: MaterialApp(
            home: MusicPlayerScreen(item: tapes.first, queue: tapes),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(player.effectiveIndices, [0, 2, 1]);
      await tester.tap(find.byTooltip('Queue'));
      await tester.pumpAndSettle();

      final sheet = find.byType(BottomSheet);
      final tiles = find.descendant(of: sheet, matching: find.byType(ListTile));
      expect(
        tester
            .widgetList<ListTile>(tiles)
            .map((tile) => (tile.title as Text).data)
            .toList(),
        ['One', 'Three', 'Two'],
      );
      expect(
        tester
            .widget<ReorderableListView>(find.byType(ReorderableListView))
            .buildDefaultDragHandles,
        isFalse,
      );

      await tester.tap(
        find.descendant(of: sheet, matching: find.text('Three')),
      );
      await tester.pumpAndSettle();
      expect(handler.currentItem?.title, 'Three');
      expect(player.currentIndex, 2);
    },
  );

  testWidgets('sleep timer keeps counting after the player route closes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _NativePlayer();
    addTearDown(player.dispose);
    final handler = MediaBrahAudioHandler(player: player);
    final container = ProviderContainer(
      overrides: [audioHandlerProvider.overrideWithValue(handler)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        MusicPlayerScreen(item: tapes.first, queue: tapes),
                  ),
                ),
                child: const Text('Open player'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open player'));
    await tester.pumpAndSettle();
    expect(player.playing, isTrue);

    await tester.tap(find.byTooltip('Sleep timer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 minutes'));
    await tester.pumpAndSettle();
    expect(container.read(sleepTimerProvider).minutes, 15);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerScreen), findsNothing);
    expect(player.playing, isTrue);

    await tester.pump(const Duration(minutes: 15));
    await tester.pumpAndSettle();
    expect(player.playing, isFalse);
    expect(container.read(sleepTimerProvider).isActive, isFalse);
  });

  test(
    'the background handler loads the whole queue and follows native advances',
    () async {
      final player = _NativePlayer();
      addTearDown(player.dispose);
      final handler = MediaBrahAudioHandler(player: player);
      await handler.loadQueue(
        tapes,
        initial: tapes.first,
        shuffle: false,
        repeat: LoopMode.off,
      );
      await handler.play();
      expect(player.sequence, hasLength(3));
      expect(handler.queue.value.map((item) => item.title), [
        'One',
        'Two',
        'Three',
      ]);
      expect(handler.mediaItem.value?.title, 'One');
      expect(
        handler.playbackState.value.controls,
        contains(MediaControl.skipToNext),
      );

      player.advanceOnPlatform(1);
      expect(handler.mediaItem.value?.title, 'Two');
      expect(handler.playbackState.value.queueIndex, 1);
      expect(player.playing, isTrue);
      expect(player.loads, 1);

      await handler.skipToNext();
      expect(handler.mediaItem.value?.title, 'Three');
      player.position = const Duration(minutes: 1);
      player.finishOnPlatform();
      await Future<void>.delayed(Duration.zero);
      expect(player.playing, isFalse);
      expect(player.position, Duration.zero);
    },
  );

  test(
    'shuffle all starts another song and media skips follow the shuffled order',
    () async {
      final player = _NativePlayer();
      addTearDown(player.dispose);
      final handler = MediaBrahAudioHandler(player: player);
      await handler.loadQueue(
        tapes,
        initial: tapes.first,
        shuffle: false,
        repeat: LoopMode.off,
      );
      await handler.shuffleAll();
      expect(player.shuffleModeEnabled, isTrue);
      expect(handler.mediaItem.value?.title, 'Three');
      expect(
        handler.playbackState.value.shuffleMode,
        AudioServiceShuffleMode.all,
      );
      expect(PlayerPreferences().shuffle, isTrue);

      await handler.setRepeatMode(AudioServiceRepeatMode.one);
      expect(player.loopMode, LoopMode.one);
      await handler.skipToNext();
      expect(handler.mediaItem.value?.title, 'Two');
      await handler.skipToPrevious();
      expect(handler.mediaItem.value?.title, 'Three');

      await handler.setShuffleMode(AudioServiceShuffleMode.none);
      await handler.skipToPrevious();
      expect(handler.mediaItem.value?.title, 'Two');
      expect(PlayerPreferences().shuffle, isFalse);
    },
  );

  test(
    'a wrapped shuffle pass draws a fresh order for the next cycle',
    () async {
      final player = _NativePlayer();
      addTearDown(player.dispose);
      final handler = MediaBrahAudioHandler(player: player);
      await handler.loadQueue(
        tapes,
        initial: tapes.first,
        shuffle: true,
        repeat: LoopMode.all,
      );
      final order = List<int>.of(player.effectiveIndices);
      final before = player.shuffles;

      // Reach the end of the pass, then let the native queue wrap around.
      player.advanceOnPlatform(order.last);
      await pumpEventQueue();
      expect(player.shuffles, before);
      player.advanceOnPlatform(order.first);
      await pumpEventQueue();
      expect(player.shuffles, before + 1);

      // Normal mid-pass moves never re-randomise.
      final refreshed = List<int>.of(player.effectiveIndices);
      player.advanceOnPlatform(refreshed[1]);
      await pumpEventQueue();
      expect(player.shuffles, before + 1);
    },
  );

  test('vaulting the current tape pauses playback and takes it out of the native queue', () async {
    final player = _NativePlayer();
    addTearDown(player.dispose);
    final handler = MediaBrahAudioHandler(player: player);
    await handler.loadQueue(
      tapes,
      initial: tapes[1],
      shuffle: false,
      repeat: LoopMode.off,
    );
    await player.play();

    await handler.hidePrivateTracks({'Two'}, includeCurrent: true);

    expect(player.playing, isFalse);
    expect(handler.queue.value.map((item) => item.title), ['One', 'Three']);
    expect(handler.currentItem?.title, isNot('Two'));
  });

  test(
    'removing a tape from the Windows deck queue drops its shuffle slot',
    () {
      final deck = DeckPlayback();
      addTearDown(deck.dispose);
      deck.setSkipHandlers(
        enabled: false,
        queue: tapes,
        shuffledOrder: const ['Three', 'One', 'Two'],
      );

      deck.removeFromQueue('Two');

      expect(deck.queue.map((item) => item.title), ['One', 'Three']);
      expect(deck.shuffledOrder, ['Three', 'One']);
    },
  );

  test(
    'unplayable initial tape falls back to the first playable queue entry',
    () async {
      final player = _NativePlayer();
      addTearDown(player.dispose);
      final handler = MediaBrahAudioHandler(player: player);
      final broken = MediaItem(
        id: 'Broken',
        title: 'Broken',
        localPath: '',
        kind: MediaKind.audio,
        format: 'mp3',
        createdAt: DateTime(2026),
      );

      await handler.loadQueue(
        [broken, tapes[0], tapes[1]],
        initial: broken,
        shuffle: false,
        repeat: LoopMode.off,
      );

      expect(player.sequence, hasLength(2));
      expect(player.currentIndex, 0);
      expect(handler.currentItem?.title, 'One');
      expect(handler.mediaItem.value?.title, 'One');
      expect(handler.queue.value.map((item) => item.title), ['One', 'Two']);
    },
  );

  test(
    'a queue with no playable tapes fails clearly without loading',
    () async {
      final player = _NativePlayer();
      addTearDown(player.dispose);
      final handler = MediaBrahAudioHandler(player: player);
      final broken = MediaItem(
        id: 'Broken',
        title: 'Broken',
        localPath: '',
        kind: MediaKind.audio,
        format: 'mp3',
        createdAt: DateTime(2026),
      );

      await expectLater(
        handler.loadQueue(
          [broken],
          initial: broken,
          shuffle: false,
          repeat: LoopMode.off,
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('No playable'),
          ),
        ),
      );
      expect(player.loads, 0);
      expect(handler.currentItem, isNull);
    },
  );

  test(
    'vault relock takes private upcoming tracks out of the native queue',
    () async {
      final player = _NativePlayer();
      addTearDown(player.dispose);
      final handler = MediaBrahAudioHandler(player: player);
      await handler.loadQueue(
        tapes,
        initial: tapes[1],
        shuffle: false,
        repeat: LoopMode.off,
      );
      await handler.hidePrivateTracks({'One', 'Two', 'Three'});
      expect(handler.queue.value.single.title, 'Two');
      expect(handler.mediaItem.value?.title, 'Two');
      expect(handler.playbackState.value.queueIndex, 0);
    },
  );

  Future<
    ({ProviderContainer container, _NativePlayer player, _MemoryRepo repo})
  >
  openMusic(
    WidgetTester tester,
    List<MediaItem> items, {
    MediaItem? item,
    List<MediaItem>? queue,
    Duration? startAt,
  }) async {
    final player = _NativePlayer();
    addTearDown(player.dispose);
    final repo = _MemoryRepo(items);
    final handler = MediaBrahAudioHandler(player: player);
    final container = ProviderContainer(
      overrides: [
        audioHandlerProvider.overrideWithValue(handler),
        libraryRepositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith(_LibraryWithoutScan.new),
      ],
    );
    addTearDown(container.dispose);
    container.read(libraryProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: MusicPlayerScreen(
            item: item ?? items.first,
            queue: queue,
            startAt: startAt,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (container: container, player: player, repo: repo);
  }

  testWidgets('music speed is saved, applied and restored', (tester) async {
    final opened = await openMusic(tester, [tapes.first]);
    expect(opened.player.speed, 1);
    expect(find.text('1.0x'), findsOneWidget);

    await tester.tap(find.byTooltip('Playback speed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5x'));
    await tester.pumpAndSettle();

    expect(opened.player.speed, 1.5);
    expect(PlayerPreferences().musicSpeed, 1.5);
    expect(find.text('1.5x'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final reopened = await openMusic(tester, [tapes.first]);
    expect(reopened.player.speed, 1.5);
    expect(find.text('1.5x'), findsOneWidget);
  });

  testWidgets('music resumes from the saved position', (tester) async {
    final item = tapes.first.copyWith(
      positionSeconds: 30,
      durationSeconds: 120,
    );
    final opened = await openMusic(tester, [item]);
    expect(opened.player.position, const Duration(seconds: 30));
  });

  testWidgets('an explicit start position overrides saved progress', (
    tester,
  ) async {
    final item = tapes.first.copyWith(
      positionSeconds: 30,
      durationSeconds: 120,
    );
    final opened = await openMusic(tester, [
      item,
    ], startAt: const Duration(seconds: 12));
    expect(opened.player.position, const Duration(seconds: 12));
  });

  testWidgets('audio already near the end starts from the beginning', (
    tester,
  ) async {
    final item = tapes.first.copyWith(
      positionSeconds: 119,
      durationSeconds: 120,
    );
    final opened = await openMusic(tester, [item]);
    expect(opened.player.position, Duration.zero);
  });

  testWidgets('pausing saves audio progress', (tester) async {
    final item = tapes.first.copyWith(durationSeconds: 120);
    final opened = await openMusic(tester, [item]);
    opened.player.position = const Duration(seconds: 25);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();

    expect(opened.player.playing, isFalse);
    expect(opened.repo.items.single.positionSeconds, 25);
  });

  testWidgets('periodic playback saves audio progress', (tester) async {
    final item = tapes.first.copyWith(durationSeconds: 120);
    final opened = await openMusic(tester, [item]);
    opened.player.position = const Duration(seconds: 18);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();

    expect(opened.repo.items.single.positionSeconds, 18);
  });

  testWidgets('disposing the music player saves audio progress', (
    tester,
  ) async {
    final item = tapes.first.copyWith(durationSeconds: 120);
    final opened = await openMusic(tester, [item]);
    opened.player.position = const Duration(seconds: 37);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    expect(opened.repo.items.single.positionSeconds, 37);
  });

  testWidgets('finishing an audio tape clears its saved progress', (
    tester,
  ) async {
    final item = tapes.first.copyWith(durationSeconds: 120);
    final opened = await openMusic(tester, [item]);
    opened.player.position = const Duration(seconds: 45);
    opened.player.finishOnPlatform();
    await tester.pumpAndSettle();

    expect(opened.repo.items.single.positionSeconds, 0);
  });
}
