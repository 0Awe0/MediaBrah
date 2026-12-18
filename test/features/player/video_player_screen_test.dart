import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/storage/library_repository.dart';
import 'package:mediabrah/features/library/library_provider.dart';
import 'package:mediabrah/features/player/video_player_screen.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _FakeVideoPlatform extends VideoPlayerPlatform {
  _FakeVideoPlatform({this.failSeek = false, this.size = const Size(640, 360)});

  final bool failSeek;
  final Size size;
  static const duration = Duration(minutes: 2);
  final Map<int, Duration> _positions = {};
  final List<Duration> seeks = [];
  int _nextId = 1;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async =>
      _nextId++;

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream<VideoEvent>.value(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: duration,
      size: size,
    ),
  );

  @override
  Future<void> dispose(int playerId) async {}

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> play(int playerId) async {}

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    if (failSeek) {
      throw PlatformException(code: 'seek-failed');
    }
    seeks.add(position);
    _positions[playerId] = position;
  }

  @override
  Future<Duration> getPosition(int playerId) async =>
      _positions[playerId] ?? Duration.zero;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox(key: ValueKey('fake-video-view'));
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

class _FailingRepo extends _MemoryRepo {
  _FailingRepo(super.items);

  @override
  Future<void> updateProgress(String id, int positionSeconds) async {
    throw const FileSystemException('disk full');
  }
}

class _LibraryWithoutStartupScan extends LibraryNotifier {
  @override
  Future<int> scanAndImportDownloads({bool refreshKnownFiles = true}) async =>
      0;
}

MediaItem _video({int positionSeconds = 0}) => MediaItem(
  id: 'video',
  title: 'Test tape',
  localPath: '/missing/video.mp4',
  sourceUrl: 'https://example.com/video.mp4',
  kind: MediaKind.video,
  format: 'mp4',
  createdAt: DateTime(2026),
  positionSeconds: positionSeconds,
);

void main() {
  Future<({ProviderContainer container, _FakeVideoPlatform platform})>
  openVideo(
    WidgetTester tester, {
    required _MemoryRepo repo,
    _FakeVideoPlatform? platform,
    MediaItem? item,
  }) async {
    final fake = platform ?? _FakeVideoPlatform();
    final original = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = fake;
    addTearDown(() => VideoPlayerPlatform.instance = original);
    final video = item ?? _video();
    final container = ProviderContainer(
      overrides: [
        libraryRepositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith(_LibraryWithoutStartupScan.new),
      ],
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
                    builder: (_) => VideoPlayerScreen(item: video),
                  ),
                ),
                child: const Text('Open video'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open video'));
    await tester.pumpAndSettle();
    return (container: container, platform: fake);
  }

  testWidgets('saves progress on system back and refreshes the library', (
    tester,
  ) async {
    final repo = _MemoryRepo([_video()]);
    final opened = await openVideo(tester, repo: repo);
    expect(find.byTooltip('Forward 10 seconds'), findsOneWidget);

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Forward 10 seconds'));
      // The player's double-tap detector delays taps past tap timeout.
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(opened.platform.seeks.last, const Duration(seconds: 30));

    // Simulate Android/system back instead of the on-screen back button.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(VideoPlayerScreen), findsNothing);
    expect(repo.updateProgressCalls, 1);
    expect(repo.items.single.positionSeconds, 30);
    expect(
      opened.container.read(libraryProvider).items.single.positionSeconds,
      30,
    );
  });

  testWidgets('resumes from the saved position', (tester) async {
    final item = _video(positionSeconds: 42);
    final opened = await openVideo(
      tester,
      repo: _MemoryRepo([item]),
      item: item,
    );
    expect(opened.platform.seeks, contains(const Duration(seconds: 42)));
  });

  testWidgets('portrait fullscreen scales up video and keeps back working', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openVideo(
      tester,
      repo: _MemoryRepo([_video()]),
      platform: _FakeVideoPlatform(size: const Size(144, 256)),
    );
    await tester.tap(find.byTooltip('Fullscreen'));
    await tester.pumpAndSettle();

    final view = find.byKey(const ValueKey('fake-video-view'));
    final topLeft = tester.getTopLeft(view);
    final bottomRight = tester.getBottomRight(view);
    expect(bottomRight.dx - topLeft.dx, closeTo(320, 0.01));
    expect(bottomRight.dy - topLeft.dy, closeTo(320 * 256 / 144, 0.01));
    expect(find.byTooltip('Exit fullscreen'), findsNothing);

    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(const Offset(160, 20));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Exit fullscreen'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(VideoPlayerScreen), findsOneWidget);
    expect(find.byTooltip('Fullscreen'), findsOneWidget);
  });

  testWidgets('does not resume a tape that was already at the end', (
    tester,
  ) async {
    final item = _video(positionSeconds: 119);
    final opened = await openVideo(
      tester,
      repo: _MemoryRepo([item]),
      item: item,
    );
    expect(opened.platform.seeks, isEmpty);
  });

  testWidgets('a failed resume seek still opens the player', (tester) async {
    final item = _video(positionSeconds: 42);
    await openVideo(
      tester,
      repo: _MemoryRepo([item]),
      item: item,
      platform: _FakeVideoPlatform(failSeek: true),
    );
    expect(find.text('Could not play this tape'), findsNothing);
    expect(find.byTooltip('Play'), findsOneWidget);
  });

  testWidgets('a failed progress save still leaves the player', (tester) async {
    await openVideo(tester, repo: _FailingRepo([_video()]));
    await tester.tap(find.byTooltip('Back'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.byType(VideoPlayerScreen), findsNothing);
  });
}
