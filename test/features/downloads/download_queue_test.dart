import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/download_engine.dart';
import 'package:mediabrah/core/engine/download_engine_provider.dart';
import 'package:mediabrah/core/engine/download_job.dart';
import 'package:mediabrah/core/engine/download_paths.dart';
import 'package:mediabrah/core/engine/media_metadata.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/settings/app_preferences.dart';
import 'package:mediabrah/core/storage/library_repository.dart';
import 'package:mediabrah/features/downloads/download_presets.dart';
import 'package:mediabrah/features/downloads/download_queue.dart';
import 'package:mediabrah/features/downloads/download_task.dart';
import 'package:mediabrah/features/library/library_provider.dart';
import 'package:mediabrah/core/settings/ui_preferences.dart';

class _FakeLibraryRepo implements LibraryRepository {
  @override
  Future<List<MediaItem>> loadAll() async => <MediaItem>[];

  @override
  List<MediaItem> loadAllSync() => <MediaItem>[];

  @override
  Future<void> saveAll(List<MediaItem> items) async {}

  @override
  Future<MediaItem?> findById(String id) async => null;

  @override
  Future<void> upsert(MediaItem item) async {}

  @override
  Future<bool> update(
    String id,
    MediaItem Function(MediaItem) transform,
  ) async => false;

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

class _FolderPreferences extends AppPreferencesNotifier {
  @override
  AppPreferences build() => const AppPreferences();

  @override
  Future<void> setDownloadDirectory(String? path) async {
    state = state.copyWith(
      downloadDirectory: path,
      clearDownloadDirectory: path == null,
    );
  }
}

void main() {
  test(
    'download chunks are coalesced without delaying processing status',
    () async {
      final engine = FakeEngine();
      final container = ProviderContainer.test(
        overrides: [downloadEngineProvider.overrideWithValue(engine)],
      );
      final queue = container.read(downloadQueueProvider.notifier);
      final id = queue.enqueue(
        url: Uri.parse('https://example.com/large.mp3'),
        title: 'Large tape',
        preset: DownloadPreset.audioMp3,
      );
      await settle();
      var updates = 0;
      container.listen(
        downloadQueueProvider.select((state) => state.taskById(id)?.progress),
        (_, _) => updates++,
      );
      final session = engine.sessions.single;
      for (var i = 0; i < 100; i++) {
        session.emit(DownloadProgress(downloadedBytes: i, totalBytes: 100));
      }
      session.emit(const DownloadProgress(stage: DownloadStage.processing));
      await settle();
      expect(updates, inInclusiveRange(2, 10));
      expect(
        container.read(downloadQueueProvider).taskById(id)?.progress.stage,
        DownloadStage.processing,
      );
    },
  );

  testWidgets('YouTube jobs wait after a 429 while direct downloads continue', (
    tester,
  ) async {
    final engine = FakeEngine();
    final container = ProviderContainer(
      overrides: [
        downloadEngineProvider.overrideWithValue(engine),
        libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
      ],
    );
    try {
      final queue = container.read(downloadQueueProvider.notifier);
      queue.setMaxConcurrent(2);
      final first = queue.enqueue(
        url: Uri.parse('https://youtu.be/abcdefghijk'),
        title: 'First YouTube song',
        preset: DownloadPreset.audioMp3,
      );
      final second = queue.enqueue(
        url: Uri.parse('https://youtu.be/lmnopqrstuv'),
        title: 'Second YouTube song',
        preset: DownloadPreset.audioMp3,
      );
      await tester.pump();
      expect(engine.jobs, hasLength(1));

      engine.sessions.first.fail('ERROR: HTTP Error 429: Too Many Requests');
      await tester.pump();
      expect(container.read(downloadQueueProvider).youtubeCoolingDown, isTrue);
      expect(
        container.read(downloadQueueProvider).taskById(first)?.isQueued,
        isTrue,
      );
      final direct = queue.enqueue(
        url: Uri.parse('https://example.com/direct.mp3'),
        title: 'Direct',
        preset: DownloadPreset.audioMp3,
      );
      await tester.pump(const Duration(seconds: 59));
      expect(engine.jobs, hasLength(2));
      expect(
        container.read(downloadQueueProvider).taskById(direct)?.isRunning,
        isTrue,
      );
      expect(
        container.read(downloadQueueProvider).taskById(second)?.isQueued,
        isTrue,
      );
      await tester.pump(const Duration(seconds: 1, milliseconds: 1));
      await tester.pump();
      expect(container.read(downloadQueueProvider).youtubeCoolingDown, isFalse);
      expect(engine.jobs, hasLength(3));
      expect(engine.jobs.last.url, engine.jobs.first.url);

      engine.sessions.last.fail(
        'YouTube request failed because of rate limiting',
      );
      await tester.pump();
      await tester.pump(const Duration(minutes: 1, seconds: 59));
      expect(engine.jobs, hasLength(3));
      await tester.pump(const Duration(seconds: 1, milliseconds: 1));
      await tester.pump();
      expect(engine.jobs, hasLength(4));
      expect(engine.jobs.last.url, engine.jobs.first.url);

      engine.sessions.last.fail('HTTP 429');
      await tester.pump();
      await tester.pump(const Duration(minutes: 4));
      await tester.pump();
      expect(engine.jobs, hasLength(5));
      engine.sessions.last.fail('HTTP 429');
      await tester.pump();
      expect(
        container.read(downloadQueueProvider).taskById(first)?.status,
        DownloadStatus.failed,
      );
      await tester.pump(const Duration(minutes: 4));
      await tester.pump();
      expect(engine.jobs, hasLength(6));
      expect(engine.jobs.last.url, Uri.parse('https://youtu.be/lmnopqrstuv'));
    } finally {
      container.dispose();
    }
  });

  testWidgets('YouTube backoff resets after a successful download', (
    tester,
  ) async {
    final engine = FakeEngine();
    final container = ProviderContainer(
      overrides: [
        downloadEngineProvider.overrideWithValue(engine),
        libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
      ],
    );
    try {
      final queue = container.read(downloadQueueProvider.notifier);
      queue.setMaxConcurrent(1);
      queue.enqueue(
        url: Uri.parse('https://youtu.be/abcdefghijk'),
        title: 'First',
        preset: DownloadPreset.audioMp3,
      );
      await tester.pump();
      expect(engine.jobs, hasLength(1));

      engine.sessions.last.fail('HTTP Error 429');
      await tester.pump();
      expect(container.read(downloadQueueProvider).youtubeCoolingDown, isTrue);
      await tester.pump(const Duration(minutes: 1, seconds: 1));
      await tester.pump();
      expect(engine.jobs, hasLength(2));

      engine.sessions.last.complete(filePath: 'first.mp3');
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      queue.enqueue(
        url: Uri.parse('https://youtu.be/lmnopqrstuv'),
        title: 'Second',
        preset: DownloadPreset.audioMp3,
      );
      await tester.pump();
      expect(engine.jobs, hasLength(3));

      engine.sessions.last.fail('HTTP 429');
      await tester.pump();
      await tester.pump(const Duration(seconds: 59));
      expect(engine.jobs, hasLength(3));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(engine.jobs, hasLength(4));
    } finally {
      container.dispose();
    }
  });

  test('changing or resetting the folder preserves queued tapes', () async {
    final container = ProviderContainer.test(
      overrides: [appPreferencesProvider.overrideWith(_FolderPreferences.new)],
    );
    final queue = container.read(downloadQueueProvider.notifier);
    queue.setWifiOnly(true);
    queue.setOnWifi(false);
    final id = queue.enqueue(
      url: Uri.parse('https://example.com/tape.mp3'),
      title: 'Waiting tape',
      preset: DownloadPreset.audioMp3,
    );
    final preferences = container.read(appPreferencesProvider.notifier);

    const cardPath =
        '/storage/1234-ABCD/Android/data/com.mediabrah/files/MediaBrah';
    await preferences.setDownloadDirectory(cardPath);
    expect(container.read(downloadQueueProvider).downloadDirectory, cardPath);
    expect(
      container.read(downloadQueueProvider).taskById(id)?.isQueued,
      isTrue,
    );

    await preferences.setDownloadDirectory(null);
    expect(
      container.read(downloadQueueProvider).downloadDirectory,
      DownloadPaths.defaultDirectory,
    );
    expect(
      container.read(downloadQueueProvider).taskById(id)?.isQueued,
      isTrue,
    );
  });

  test(
    'unfinished downloads survive restart as paused with original options',
    () async {
      final engine = FakeEngine();
      final first = ProviderContainer(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = first.read(downloadQueueProvider.notifier);
      queue.setMaxConcurrent(1);
      queue.enqueue(
        url: Uri.parse('https://youtu.be/abcdefghijk'),
        title: 'Running tape',
        preset: DownloadPreset.audioOpus,
        extraArguments: ['--audio-quality', '128K'],
        fetchLyrics: true,
      );
      await settle();
      queue.enqueue(
        url: Uri.parse('https://youtu.be/lmnopqrstuv'),
        title: 'Waiting tape',
        preset: DownloadPreset.video720,
      );
      first.dispose();
      await settle();
      final nextEngine = FakeEngine();
      final second = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(nextEngine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final restored = second.read(downloadQueueProvider).tasks;
      expect(restored, hasLength(2));
      expect(restored.every((task) => task.isPaused), isTrue);
      expect(nextEngine.jobs, isEmpty);
      expect(restored.first.preset, DownloadPreset.audioOpus);
      expect(restored.first.extraArguments, ['--audio-quality', '128K']);
      expect(restored.first.fetchLyrics, isTrue);
      second.read(downloadQueueProvider.notifier).resume(restored.first.id);
      await settle();
      expect(nextEngine.jobs, hasLength(1));
      expect(nextEngine.jobs.single.url, restored.first.url);
    },
  );

  test('history limit retains unfinished work and skips damaged records', () {
    UiPreferences().write('downloadHistory', {
      'tasks': [
        {'id': 'bad', 'url': 123},
        for (var i = 0; i < 105; i++)
          DownloadTask(
            id: '$i',
            url: Uri.parse('https://example.com/$i.mp3'),
            title: 'Tape $i',
            preset: DownloadPreset.audioMp3,
            createdAt: DateTime(2026).add(Duration(seconds: i)),
          ).toJson(),
      ],
    });
    final container = ProviderContainer.test();
    final restored = container.read(downloadQueueProvider).tasks;
    expect(restored, hasLength(105));
    expect(restored.every((task) => task.isPaused), isTrue);
  });

  test('network loss stops active work but preserves manual pause and cancellation', () async {
    final engine = FakeEngine();
    final container = ProviderContainer.test(
      overrides: [
        downloadEngineProvider.overrideWithValue(engine),
        libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
      ],
    );
    final queue = container.read(downloadQueueProvider.notifier);
    queue.setWifiOnly(true);
    final first = queue.enqueue(
      url: Uri.parse('https://example.com/first.mp3'),
      title: 'First',
      preset: DownloadPreset.audioMp3,
    );
    final second = queue.enqueue(
      url: Uri.parse('https://example.com/second.mp3'),
      title: 'Second',
      preset: DownloadPreset.audioMp3,
    );
    await settle();
    await queue.pause(second);
    queue.setOnWifi(false);
    await settle();
    expect(engine.sessions.every((s) => s.stopped), isTrue);
    expect(
      container.read(downloadQueueProvider).taskById(first)!.isQueued,
      isTrue,
    );
    expect(
      container.read(downloadQueueProvider).taskById(second)!.isPaused,
      isTrue,
    );
    queue.setOnWifi(true);
    await settle();
    expect(engine.jobs, hasLength(3));
    expect(
      container.read(downloadQueueProvider).taskById(second)!.isPaused,
      isTrue,
    );
    queue.setOnWifi(false);
    await queue.cancel(first);
    queue.setOnWifi(true);
    await settle();
    expect(engine.jobs, hasLength(3));
    expect(
      container.read(downloadQueueProvider).taskById(first)!.status,
      DownloadStatus.cancelled,
    );
  });

  test(
    'network flapping during engine startup cannot create duplicate sessions',
    () async {
      final engine = _DelayedEngine();
      final container = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = container.read(downloadQueueProvider.notifier);
      queue.setWifiOnly(true);
      queue.enqueue(
        url: Uri.parse('https://example.com/flapping.mp3'),
        title: 'First',
        preset: DownloadPreset.audioMp3,
      );
      await settle();
      queue.setOnWifi(false);
      queue.setOnWifi(true);
      await settle();
      expect(engine.jobs, hasLength(1));
      engine.ready.complete();
      await settle();
      expect(engine.sessions.first.stopped, isTrue);
      expect(engine.jobs, hasLength(2));
      expect(engine.sessions.last.stopped, isFalse);
    },
  );

  group('DownloadQueue', () {
    test('starts a task, tracks progress and completes it', () async {
      final engine = FakeEngine();
      final container = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = container.read(downloadQueueProvider.notifier);

      final id = queue.enqueue(
        url: Uri.parse('https://youtu.be/abc12345678'),
        title: 'Test tape',
        preset: DownloadPreset.video1080,
        thumbnailUrl: 'https://example.com/thumb.jpg',
        channel: 'Tape Lord',
        duration: const Duration(minutes: 3),
      );
      await settle();

      expect(engine.jobs, hasLength(1));
      final job = engine.jobs.single;
      expect(job.url.toString(), 'https://youtu.be/abc12345678');
      expect(job.formatSelector, DownloadPreset.video1080.formatSelector);
      expect(job.playlist, isFalse);
      expect(job.outputTemplate, contains('%(title)s.%(ext)s'));

      final session = engine.sessions.single;
      expect(
        container.read(downloadQueueProvider).taskById(id)!.status,
        DownloadStatus.running,
      );

      session.emit(
        const DownloadProgress(
          stage: DownloadStage.downloading,
          fraction: 0.4,
          downloadedBytes: 40,
          totalBytes: 100,
          speed: 2048,
          eta: Duration(seconds: 3),
        ),
      );
      await settle();

      var task = container.read(downloadQueueProvider).taskById(id)!;
      expect(task.fraction, 0.4);
      expect(task.progress.speed, 2048);
      expect(task.progress.eta, const Duration(seconds: 3));

      session.complete(filePath: r'C:\media\tape.mp4');
      await settle();

      task = container.read(downloadQueueProvider).taskById(id)!;
      expect(task.status, DownloadStatus.completed);
      expect(task.filePath, r'C:\media\tape.mp4');
      expect(task.fraction, 1);
      expect(task.error, isNull);
    });

    test('respects the parallel limit', () async {
      final engine = FakeEngine();
      final container = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = container.read(downloadQueueProvider.notifier);
      queue.setMaxConcurrent(1);

      final first = queue.enqueue(
        url: Uri.parse('https://example.com/first.mp4'),
        title: 'First',
        preset: DownloadPreset.videoBest,
      );
      final second = queue.enqueue(
        url: Uri.parse('https://example.com/second.mp4'),
        title: 'Second',
        preset: DownloadPreset.videoBest,
      );
      await settle();

      expect(engine.jobs, hasLength(1));
      expect(
        container.read(downloadQueueProvider).taskById(first)!.status,
        DownloadStatus.running,
      );
      expect(
        container.read(downloadQueueProvider).taskById(second)!.status,
        DownloadStatus.queued,
      );

      engine.sessions.single.complete(filePath: 'first.mp4');
      await settle();

      expect(engine.jobs, hasLength(2));
      expect(
        container.read(downloadQueueProvider).taskById(second)!.status,
        DownloadStatus.running,
      );
    });

    test('pauses a running task and resumes it', () async {
      final engine = FakeEngine();
      final container = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = container.read(downloadQueueProvider.notifier);

      final id = queue.enqueue(
        url: Uri.parse('https://example.com/pausable.mp3'),
        title: 'Pause me',
        preset: DownloadPreset.audioMp3,
      );
      await settle();
      final session = engine.sessions.single;

      await queue.pause(id);
      await settle();

      expect(session.stopped, isTrue);
      expect(
        container.read(downloadQueueProvider).taskById(id)!.status,
        DownloadStatus.paused,
      );

      queue.resume(id);
      await settle();

      expect(engine.jobs, hasLength(2));
      expect(
        container.read(downloadQueueProvider).taskById(id)!.status,
        DownloadStatus.running,
      );
    });

    test('cancels and retries a task', () async {
      final engine = FakeEngine();
      final container = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = container.read(downloadQueueProvider.notifier);

      final id = queue.enqueue(
        url: Uri.parse('https://example.com/cancellable.mp4'),
        title: 'Cancel me',
        preset: DownloadPreset.video720,
      );
      await settle();
      final session = engine.sessions.single;

      await queue.cancel(id);
      await settle();

      expect(session.stopped, isTrue);
      expect(
        container.read(downloadQueueProvider).taskById(id)!.status,
        DownloadStatus.cancelled,
      );

      queue.retry(id);
      await settle();

      expect(engine.jobs, hasLength(2));
      expect(
        container.read(downloadQueueProvider).taskById(id)!.status,
        DownloadStatus.running,
      );
    });

    test('records failures and retries them', () async {
      final engine = FakeEngine();
      final container = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = container.read(downloadQueueProvider.notifier);

      final id = queue.enqueue(
        url: Uri.parse('https://example.com/retry.mp4'),
        title: 'Broken tape',
        preset: DownloadPreset.video480,
      );
      await settle();
      engine.sessions.single.fail('ERROR: Video unavailable');
      await settle();

      var task = container.read(downloadQueueProvider).taskById(id)!;
      expect(task.status, DownloadStatus.failed);
      expect(task.error, contains('Video unavailable'));

      queue.retry(id);
      await settle();

      task = container.read(downloadQueueProvider).taskById(id)!;
      expect(task.status, DownloadStatus.running);
      expect(task.error, isNull);
    });

    test('waits for Wi-Fi when the setting is on', () async {
      final engine = FakeEngine();
      final container = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = container.read(downloadQueueProvider.notifier);
      queue.setWifiOnly(true);
      queue.setOnWifi(false);

      final id = queue.enqueue(
        url: Uri.parse('https://youtu.be/abc12345678'),
        title: 'Wait for Wi-Fi',
        preset: DownloadPreset.videoBest,
      );
      await settle();

      expect(engine.jobs, isEmpty);
      expect(
        container.read(downloadQueueProvider).taskById(id)!.status,
        DownloadStatus.queued,
      );

      queue.setOnWifi(true);
      await settle();

      expect(engine.jobs, hasLength(1));
      expect(
        container.read(downloadQueueProvider).taskById(id)!.status,
        DownloadStatus.running,
      );
    });

    test('pauseAll and resumeAll stop and restart every task', () async {
      final engine = FakeEngine();
      final container = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = container.read(downloadQueueProvider.notifier);

      queue.enqueue(
        url: Uri.parse('https://example.com/one.mp4'),
        title: 'One',
        preset: DownloadPreset.videoBest,
      );
      queue.enqueue(
        url: Uri.parse('https://example.com/two.mp4'),
        title: 'Two',
        preset: DownloadPreset.videoBest,
      );
      await settle();
      expect(engine.sessions, hasLength(2));

      await queue.pauseAll();
      await settle();

      var state = container.read(downloadQueueProvider);
      expect(state.isPaused, isTrue);
      expect(state.tasks.every((task) => task.isPaused), isTrue);
      expect(engine.sessions.every((session) => session.stopped), isTrue);

      queue.resumeAll();
      await settle();

      state = container.read(downloadQueueProvider);
      expect(state.isPaused, isFalse);
      expect(state.runningCount, 2);
      expect(engine.jobs, hasLength(4));
    });

    test('resumeAll leaves manually paused tasks paused', () async {
      final engine = FakeEngine();
      final container = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = container.read(downloadQueueProvider.notifier);

      final manual = queue.enqueue(
        url: Uri.parse('https://example.com/manual.mp4'),
        title: 'Manual',
        preset: DownloadPreset.videoBest,
      );
      final automatic = queue.enqueue(
        url: Uri.parse('https://example.com/auto.mp4'),
        title: 'Automatic',
        preset: DownloadPreset.videoBest,
      );
      await settle();
      expect(engine.sessions, hasLength(2));

      await queue.pause(manual);
      await settle();
      await queue.pauseAll();
      await settle();
      expect(
        container.read(downloadQueueProvider).taskById(manual)!.isPaused,
        isTrue,
      );
      expect(
        container.read(downloadQueueProvider).taskById(automatic)!.isPaused,
        isTrue,
      );

      queue.resumeAll();
      await settle();

      final state = container.read(downloadQueueProvider);
      expect(state.isPaused, isFalse);
      expect(state.taskById(manual)!.status, DownloadStatus.paused);
      expect(state.taskById(automatic)!.status, DownloadStatus.running);
      expect(engine.jobs, hasLength(3));
      expect(engine.jobs.last.url, engine.jobs[1].url);
    });

    test('clears completed tasks but keeps the rest', () async {
      final engine = FakeEngine();
      final container = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = container.read(downloadQueueProvider.notifier);

      queue.enqueue(
        url: Uri.parse('https://youtu.be/aaaaaaaaaaa'),
        title: 'Done',
        preset: DownloadPreset.videoBest,
      );
      queue.enqueue(
        url: Uri.parse('https://youtu.be/bbbbbbbbbbb'),
        title: 'Still going',
        preset: DownloadPreset.videoBest,
      );
      await settle();

      engine.sessions.first.complete(filePath: 'done.mp4');
      await settle();
      queue.clearCompleted();

      final state = container.read(downloadQueueProvider);
      expect(state.tasks, hasLength(1));
      expect(state.tasks.single.title, 'Still going');
    });

    test(
      'builds audio jobs with conversion flags and playlist folders',
      () async {
        final engine = FakeEngine();
        final container = ProviderContainer.test(
          overrides: [
            downloadEngineProvider.overrideWithValue(engine),
            libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
          ],
        );
        final queue = container.read(downloadQueueProvider.notifier);

        queue.enqueue(
          url: Uri.parse('https://www.youtube.com/playlist?list=PL1'),
          title: 'Mixtape',
          preset: DownloadPreset.audioMp3,
          playlist: true,
        );
        await settle();

        final job = engine.jobs.single;
        expect(job.playlist, isTrue);
        expect(job.extraArguments, containsAll(['--extract-audio', 'mp3']));
        expect(job.outputTemplate, contains('%(playlist_title|Playlist)s'));
      },
    );

    test('restores completed history and re-downloads an entry', () async {
      final engine = FakeEngine();

      final first = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final queue = first.read(downloadQueueProvider.notifier);
      queue.enqueue(
        url: Uri.parse('https://youtu.be/abc12345678'),
        title: 'Keep me',
        preset: DownloadPreset.audioMp3,
        channel: 'Tape Lord',
      );
      await settle();
      engine.sessions.single.complete(filePath: 'keep-me.mp3');
      await settle();

      final second = ProviderContainer.test(
        overrides: [
          downloadEngineProvider.overrideWithValue(engine),
          libraryRepositoryProvider.overrideWithValue(_FakeLibraryRepo()),
        ],
      );
      final restored = second.read(downloadQueueProvider);
      expect(restored.tasks, hasLength(1));
      expect(restored.tasks.single.title, 'Keep me');
      expect(restored.tasks.single.status, DownloadStatus.completed);
      expect(restored.tasks.single.preset.id, DownloadPreset.audioMp3.id);

      final newId = second
          .read(downloadQueueProvider.notifier)
          .redownload(restored.tasks.single.id);
      await settle();

      expect(newId, isNotNull);
      expect(engine.jobs, hasLength(2));
      expect(
        second.read(downloadQueueProvider).taskById(newId!)!.status,
        DownloadStatus.running,
      );
    });
  });
}

Future<void> settle() => pumpEventQueue(times: 20);

class FakeEngine implements DownloadEngine {
  final List<DownloadJob> jobs = [];
  final List<FakeSession> sessions = [];

  @override
  Future<String> version() async => 'fake-1.0';

  @override
  Future<String> updateEngine() async => 'fake update';

  @override
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false}) async =>
      throw UnimplementedError();

  @override
  Future<DownloadSession> startDownload(DownloadJob job) async {
    final session = FakeSession(job);
    jobs.add(job);
    sessions.add(session);
    return session;
  }
}

class _DelayedEngine extends FakeEngine {
  final ready = Completer<void>();

  @override
  Future<DownloadSession> startDownload(DownloadJob job) async {
    final session = await super.startDownload(job);
    await ready.future;
    return session;
  }
}

class FakeSession implements DownloadSession {
  FakeSession(this.job);

  final DownloadJob job;
  final StreamController<DownloadProgress> _progress =
      StreamController<DownloadProgress>.broadcast();
  final Completer<DownloadResult> _done = Completer<DownloadResult>();
  bool stopped = false;

  @override
  Stream<DownloadProgress> get progress => _progress.stream;

  @override
  Future<DownloadResult> get done => _done.future;

  void emit(DownloadProgress progress) => _progress.add(progress);

  void complete({String? filePath}) {
    _progress.close();
    if (!_done.isCompleted) {
      _done.complete(DownloadResult(exitCode: 0, filePath: filePath));
    }
  }

  void fail(String error) {
    _progress.close();
    if (!_done.isCompleted) {
      _done.complete(DownloadResult(exitCode: 1, error: error));
    }
  }

  @override
  Future<void> stop() async {
    stopped = true;
    _progress.close();
    if (!_done.isCompleted) {
      _done.complete(const DownloadResult(exitCode: -1, stopped: true));
    }
  }
}
