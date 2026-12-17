import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/engine/download_engine.dart';
import '../../core/engine/download_engine_provider.dart';
import '../../core/engine/download_job.dart';
import '../../core/engine/download_paths.dart';
import '../../core/engine/local_media_info.dart';
import '../../core/links/media_link.dart';
import '../../core/lyrics/track_lyrics.dart';
import '../../core/services/foreground_download_service.dart';
import '../../core/services/sound_service.dart';
import '../../core/settings/app_preferences.dart';
import '../../core/settings/ui_preferences.dart';
import '../../core/models/media_item.dart';
import '../library/library_provider.dart';
import 'download_presets.dart';
import 'download_task.dart';

/// Queue-wide settings and the current task list.
@immutable
class DownloadQueueState {
  const DownloadQueueState({
    this.tasks = const <DownloadTask>[],
    this.maxConcurrent = 2,
    this.wifiOnly = true,
    this.isPaused = false,
    this.isOnWifi = true,
    this.downloadDirectory,
    this.youtubeCoolingDown = false,
  });

  final List<DownloadTask> tasks;

  /// How many tapes download at the same time (1–5).
  final int maxConcurrent;

  /// When true the queue waits for a Wi-Fi connection on Android.
  final bool wifiOnly;

  /// Global pause. Running tasks are stopped and kept for resuming.
  final bool isPaused;

  /// Updated by the connectivity watcher on Android.
  final bool isOnWifi;
  final bool youtubeCoolingDown;

  /// Folder for finished tapes. Null until one is chosen on Android.
  final String? downloadDirectory;

  List<DownloadTask> get active =>
      tasks.where((task) => task.isRunning).toList(growable: false);

  List<DownloadTask> get pending =>
      tasks.where((task) => task.isQueued).toList(growable: false);

  List<DownloadTask> get finished =>
      tasks.where((task) => task.isFinished).toList(growable: false);

  int get runningCount => tasks.where((task) => task.isRunning).length;

  int get queuedCount => tasks.where((task) => task.isQueued).length;

  int get completedCount =>
      tasks.where((task) => task.status == DownloadStatus.completed).length;

  bool get isEmpty => tasks.isEmpty;

  bool get isBlockedByNetwork => wifiOnly && !isOnWifi;

  bool get canRun => !isPaused && !isBlockedByNetwork;

  DownloadTask? taskById(String id) {
    for (final task in tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  DownloadQueueState copyWith({
    List<DownloadTask>? tasks,
    int? maxConcurrent,
    bool? wifiOnly,
    bool? isPaused,
    bool? isOnWifi,
    String? downloadDirectory,
    bool clearDownloadDirectory = false,
    bool? youtubeCoolingDown,
  }) {
    return DownloadQueueState(
      tasks: tasks ?? this.tasks,
      maxConcurrent: maxConcurrent ?? this.maxConcurrent,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      isPaused: isPaused ?? this.isPaused,
      isOnWifi: isOnWifi ?? this.isOnWifi,
      youtubeCoolingDown: youtubeCoolingDown ?? this.youtubeCoolingDown,
      downloadDirectory: clearDownloadDirectory
          ? null
          : (downloadDirectory ?? this.downloadDirectory),
    );
  }
}

/// Owns the batch queue: scheduling, progress, pause/resume/cancel and retry.
///
/// The engine sessions live here rather than in [DownloadQueueState] so state
/// stays plain data that is easy to test and, later, persist.
class DownloadQueue extends Notifier<DownloadQueueState> {
  final Map<String, DownloadSession> _sessions = <String, DownloadSession>{};
  // Tasks paused by pauseAll(). Manually paused tasks are intentionally not
  // resumed by resumeAll().
  final Set<String> _queuePaused = <String>{};
  // Includes engines still starting or stopping. A task must never have two
  // sessions writing to the same output after a fast pause/resume.
  final Set<String> _inFlight = <String>{};
  final Map<String, int> _rateLimitRetries = {};
  Timer? _youtubeCooldown;
  Timer? _youtubeStartGap;
  String? _youtubeInFlight;
  int _consecutiveLimits = 0;
  int _nextId = 0;
  bool _disposed = false;

  @override
  DownloadQueueState build() {
    ref.onDispose(() {
      _disposed = true;
      _youtubeCooldown?.cancel();
      _youtubeStartGap?.cancel();
      for (final session in _sessions.values) {
        unawaited(session.stop());
      }
      _sessions.clear();
    });

    final saved = UiPreferences().read('downloads');
    final directory = appPreferencesProvider.select(
      (preferences) => preferences.downloadDirectory,
    );
    ref.listen(directory, (_, path) {
      final effectivePath = path ?? DownloadPaths.defaultDirectory;
      _set(
        state.copyWith(
          downloadDirectory: effectivePath,
          clearDownloadDirectory: effectivePath == null,
        ),
      );
    });
    return DownloadQueueState(
      maxConcurrent: (saved['maxConcurrent'] as int? ?? 2).clamp(1, 5),
      wifiOnly: saved['wifiOnly'] as bool? ?? true,
      downloadDirectory: ref.read(directory) ?? DownloadPaths.defaultDirectory,
      tasks: _loadHistory(),
    );
  }

  static const String _historySection = 'downloadHistory';
  static const int _historyLimit = 100;

  /// Restores history and unfinished tasks. Malformed entries are isolated.
  List<DownloadTask> _loadHistory() {
    final raw = UiPreferences().read(_historySection)['tasks'];
    if (raw is! List) return const <DownloadTask>[];
    final tasks = <DownloadTask>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      try {
        final task = DownloadTask.fromJson(Map<String, dynamic>.from(entry));
        if (task != null && !tasks.any((existing) => existing.id == task.id)) {
          tasks.add(task);
        }
      } catch (_) {
        // Keep the rest of the queue if a single saved entry is damaged.
      }
    }
    tasks.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return _retainedTasks(tasks);
  }

  List<DownloadTask> _retainedTasks(List<DownloadTask> tasks) {
    final finished = tasks.where((task) => task.isFinished).toList();
    final trimmed = finished.length > _historyLimit
        ? finished.sublist(finished.length - _historyLimit)
        : finished;
    final ids = trimmed.map((task) => task.id).toSet();
    return tasks
        .where((task) => !task.isFinished || ids.contains(task.id))
        .toList();
  }

  void _persistHistory() {
    UiPreferences().write(_historySection, {
      'tasks': [for (final task in _retainedTasks(state.tasks)) task.toJson()],
    });
  }

  /// Adds a task and starts it when a slot is free. Returns the new task id.
  String enqueue({
    required Uri url,
    required String title,
    required DownloadPreset preset,
    String? thumbnailUrl,
    String channel = 'Unknown channel',
    Duration? duration,
    bool playlist = false,
    List<String> extraArguments = const <String>[],
    bool fetchLyrics = false,
  }) {
    final id = 'dl-${DateTime.now().microsecondsSinceEpoch}-${_nextId++}';
    final task = DownloadTask(
      id: id,
      url: url,
      title: title.trim().isEmpty ? 'Untitled tape' : title.trim(),
      thumbnailUrl: thumbnailUrl,
      channel: channel,
      duration: duration,
      playlist: playlist,
      preset: preset,
      createdAt: DateTime.now(),
      extraArguments: extraArguments,
      fetchLyrics: fetchLyrics,
    );

    _set(state.copyWith(tasks: [...state.tasks, task]));
    _pump();
    return id;
  }

  /// Pauses one task. Running engines are stopped; partial files stay on disk
  /// so resuming continues with `--continue`.
  Future<void> pause(String id) async {
    final task = state.taskById(id);
    if (task == null || !task.canPause) return;
    _queuePaused.remove(id);

    _replace(id, (task) => task.copyWith(status: DownloadStatus.paused));
    await _sessions[id]?.stop();
  }

  /// Puts a paused task back in the queue.
  void resume(String id) {
    final task = state.taskById(id);
    if (task == null || !task.canResume) return;
    _queuePaused.remove(id);

    _replace(id, (task) => task.copyWith(status: DownloadStatus.queued));
    _pump();
  }

  /// Stops a task and marks it cancelled. The partial file is kept.
  Future<void> cancel(String id) async {
    final task = state.taskById(id);
    if (task == null || !task.canCancel) return;
    _queuePaused.remove(id);
    _rateLimitRetries.remove(id);

    _replace(
      id,
      (task) =>
          task.copyWith(status: DownloadStatus.cancelled, clearError: true),
    );
    await _sessions[id]?.stop();
  }

  /// Queues a failed or cancelled task again from the beginning of its file.
  void retry(String id) {
    final task = state.taskById(id);
    if (task == null || !task.canRetry) return;

    _replace(
      id,
      (task) => task.copyWith(
        status: DownloadStatus.queued,
        progress: const DownloadProgress(stage: DownloadStage.starting),
        clearError: true,
      ),
    );
    _pump();
  }

  /// Records a completed history entry again as a fresh queued job.
  String? redownload(String id) {
    final task = state.taskById(id);
    if (task == null) return null;
    return enqueue(
      url: task.url,
      title: task.title,
      preset: task.preset,
      thumbnailUrl: task.thumbnailUrl,
      channel: task.channel,
      duration: task.duration,
      playlist: task.playlist,
      extraArguments: task.extraArguments,
      fetchLyrics: task.fetchLyrics,
    );
  }

  /// Removes a task. Running tasks are stopped first.
  Future<void> remove(String id) async {
    _queuePaused.remove(id);
    _rateLimitRetries.remove(id);
    await _sessions.remove(id)?.stop();
    _set(
      state.copyWith(
        tasks: state.tasks.where((task) => task.id != id).toList(),
      ),
    );
  }

  /// Clears completed tapes from the list (files stay on disk).
  void clearCompleted() {
    _set(
      state.copyWith(
        tasks: state.tasks
            .where((task) => task.status != DownloadStatus.completed)
            .toList(),
      ),
    );
  }

  /// Stops every running task and holds the queue.
  Future<void> pauseAll() async {
    if (state.isPaused) return;
    _queuePaused
      ..clear()
      ..addAll(
        state.tasks
            .where((task) => task.isRunning || task.isQueued)
            .map((task) => task.id),
      );
    _set(
      state.copyWith(
        isPaused: true,
        tasks: [
          for (final task in state.tasks)
            if (_queuePaused.contains(task.id))
              task.copyWith(status: DownloadStatus.paused)
            else
              task,
        ],
      ),
    );
    await Future.wait(_sessions.values.map((session) => session.stop()));
  }

  /// Releases the queue and resumes only tasks paused by [pauseAll].
  void resumeAll() {
    if (!state.isPaused) return;
    final resumable = Set<String>.of(_queuePaused);
    _queuePaused.clear();
    _set(
      state.copyWith(
        isPaused: false,
        tasks: [
          for (final task in state.tasks)
            if (resumable.contains(task.id) && task.isPaused)
              task.copyWith(status: DownloadStatus.queued)
            else
              task,
        ],
      ),
    );
    _pump();
  }

  void setMaxConcurrent(int value) {
    final clamped = value < 1 ? 1 : (value > 5 ? 5 : value);
    if (clamped == state.maxConcurrent) return;
    _set(state.copyWith(maxConcurrent: clamped));
    _saveOptions();
    _pump();
  }

  void setWifiOnly(bool value) {
    if (value == state.wifiOnly) return;
    _set(state.copyWith(wifiOnly: value));
    _saveOptions();
    _pump();
  }

  void _saveOptions() => UiPreferences().write('downloads', {
    'maxConcurrent': state.maxConcurrent,
    'wifiOnly': state.wifiOnly,
  });

  /// Called by the connectivity watcher. Active tasks are stopped and requeued
  /// when a required transport disappears; manual pauses remain paused.
  void setOnWifi(bool value) {
    if (value == state.isOnWifi) return;
    _set(state.copyWith(isOnWifi: value));
    _pump();
  }

  Future<void> _importToLibrary(DownloadTask task, String? filePath) async {
    if (filePath == null || filePath.isEmpty) return;
    try {
      final repo = ref.read(libraryRepositoryProvider);
      final file = File(filePath);
      final ext = filePath.split('.').last.toLowerCase();
      final format = ext.isEmpty ? task.preset.id : ext;
      final item = MediaItem(
        id: task.id,
        title: task.title,
        localPath: filePath,
        kind: task.preset.isAudio ? MediaKind.audio : MediaKind.video,
        format: format,
        createdAt: DateTime.now(),
        sourceUrl: task.url.toString(),
        channel: task.channel,
        durationSeconds: task.duration?.inSeconds,
        sizeBytes: file.existsSync() ? file.lengthSync() : null,
        thumbnailUrl: task.thumbnailUrl,
      );
      final info = item.isMp3 ? await extractLocalMediaInfo(filePath) : null;
      final indexed = info?.applyTo(item) ?? item;
      await repo.upsert(indexed);
      if (ref.mounted) await ref.read(libraryProvider.notifier).refresh();
      if (task.fetchLyrics &&
          task.isAudio &&
          !task.extraArguments.contains('--download-sections') &&
          await TrackLyrics.read(indexed) == null) {
        final lyrics = await TrackLyrics.find(indexed);
        if (lyrics != null) await TrackLyrics.save(indexed, lyrics);
      }
    } catch (_) {
      // Best-effort; ignore storage failures.
    }
  }

  void _pump() {
    if (_disposed) return;
    if (state.isBlockedByNetwork) {
      final running = state.tasks.where((task) => task.isRunning).toList();
      for (final task in running) {
        _replace(
          task.id,
          (current) => current.copyWith(status: DownloadStatus.queued),
        );
        final session = _sessions[task.id];
        if (session != null) {
          unawaited(session.stop().catchError((Object _) {}));
        }
      }
    }
    if (Platform.isAndroid) {
      final hasRunning = state.tasks.any((t) => t.isRunning);
      if (hasRunning) {
        ForegroundDownloadService.instance.start();
      } else {
        ForegroundDownloadService.instance.stop();
      }
    }
    if (_disposed || !state.canRun) return;

    var running = _inFlight.length;
    while (running < state.maxConcurrent) {
      DownloadTask? next;
      for (final task in state.tasks) {
        if (!task.isQueued || _inFlight.contains(task.id)) continue;
        if (MediaLinkParser.isYouTubeHost(task.url.host) &&
            (_youtubeInFlight != null ||
                state.youtubeCoolingDown ||
                _youtubeStartGap?.isActive == true)) {
          continue;
        }
        next = task;
        break;
      }
      if (next == null) return;
      // Mark as running synchronously so the loop cannot pick it twice.
      _replace(
        next.id,
        (task) => task.copyWith(
          status: DownloadStatus.running,
          progress: const DownloadProgress(stage: DownloadStage.starting),
          clearError: true,
        ),
      );
      _inFlight.add(next.id);
      if (MediaLinkParser.isYouTubeHost(next.url.host)) {
        _youtubeInFlight = next.id;
        _youtubeStartGap = Timer(const Duration(seconds: 3), _pump);
      }
      unawaited(_start(next));
      running++;
    }
  }

  Future<void> _start(DownloadTask task) async {
    final directory = state.downloadDirectory;
    if (directory == null) {
      _fail(task.id, 'Pick a download folder in Settings first.');
      _release(task.id);
      return;
    }

    final DownloadEngine engine;
    try {
      engine = ref.read(downloadEngineProvider);
    } on Object catch (error) {
      _fail(task.id, error.toString());
      _release(task.id);
      return;
    }

    StreamSubscription<DownloadProgress>? progressSubscription;
    try {
      final session = await engine.startDownload(_jobFor(task, directory));
      if (_disposed) {
        await session.stop();
        return;
      }
      _sessions[task.id] = session;

      final progressClock = Stopwatch()..start();
      DownloadProgress? lastUpdate;
      progressSubscription = session.progress.listen(
        (progress) {
          if (_disposed || state.taskById(task.id)?.isRunning != true) return;
          // Data arrives in many small chunks. Keep stage and message changes
          // immediate without rebuilding the queue for every byte counter tick.
          if (progress.stage == lastUpdate?.stage &&
              progress.filePath == lastUpdate?.filePath &&
              progress.message == lastUpdate?.message &&
              progressClock.elapsedMilliseconds < 200) {
            return;
          }
          lastUpdate = progress;
          progressClock.reset();
          _replace(
            task.id,
            (current) => current.copyWith(
              progress: progress,
              filePath: progress.filePath ?? current.filePath,
            ),
          );
        },
        onError: (Object error) {
          if (!_disposed && state.taskById(task.id)?.isRunning == true) {
            _fail(task.id, _messageFor(error));
          }
        },
      );

      // Connectivity/user state may change while startDownload is awaiting the
      // native engine. Stop that late session before allowing another start.
      if (!state.canRun || state.taskById(task.id)?.isRunning != true) {
        await session.stop();
      }

      final result = await session.done;
      _sessions.remove(task.id);
      if (_disposed ||
          result.stopped ||
          state.taskById(task.id)?.isRunning != true) {
        return;
      }

      final youtube = MediaLinkParser.isYouTubeHost(task.url.host);
      final limited =
          youtube &&
          (result.rateLimited ||
              (!result.isSuccess &&
                  YouTubeRateLimitException.matches(result.error)));
      if (limited) deferYouTube();
      if (result.isSuccess) {
        _rateLimitRetries.remove(task.id);
        if (youtube && !limited) {
          _consecutiveLimits = 0;
        }
        final finishedPath = result.filePath ?? task.filePath;
        _replace(
          task.id,
          (current) => current.copyWith(
            status: DownloadStatus.completed,
            progress: DownloadProgress(
              stage: DownloadStage.completed,
              fraction: 1,
              message: result.warning,
            ),
            filePath: finishedPath,
            clearError: true,
          ),
        );
        // Best-effort: drop the finished tape into the library and refresh
        // the library screen so the new tape shows up immediately. Guard on
        // [Ref.mounted] because this runs after async gaps.
        unawaited(_importToLibrary(task, finishedPath));
        unawaited(SoundService.instance.complete());
      } else if (limited) {
        _retryAfterRateLimit(task.id);
      } else {
        _fail(task.id, _downloadErrorMessage(result.error));
      }
    } on EngineException catch (error) {
      _sessions.remove(task.id);
      if (!_disposed && state.taskById(task.id)?.isRunning == true) {
        if (error is YouTubeRateLimitException &&
            MediaLinkParser.isYouTubeHost(task.url.host)) {
          deferYouTube();
          _retryAfterRateLimit(task.id);
        } else {
          _fail(task.id, error.message);
        }
      }
    } on Object {
      _sessions.remove(task.id);
      if (!_disposed && state.taskById(task.id)?.isRunning == true) {
        _fail(task.id, 'Something went wrong while saving that tape.');
      }
    } finally {
      // The session has ended; stream teardown should not hold a queue slot.
      unawaited(progressSubscription?.cancel().catchError((Object _) {}));
      _release(task.id);
    }
  }

  void deferYouTube() {
    if (_disposed || state.youtubeCoolingDown) return;
    const delays = [
      Duration(minutes: 1),
      Duration(minutes: 2),
      Duration(minutes: 4),
    ];
    final delay = delays[_consecutiveLimits];
    if (_consecutiveLimits < delays.length - 1) _consecutiveLimits++;
    _youtubeCooldown = Timer(delay, () {
      if (_disposed) return;
      _set(state.copyWith(youtubeCoolingDown: false));
      _pump();
    });
    _set(state.copyWith(youtubeCoolingDown: true));
  }

  void _retryAfterRateLimit(String id) {
    final attempts = (_rateLimitRetries[id] ?? 0) + 1;
    if (attempts > 3) {
      _fail(
        id,
        'YouTube is still limiting requests. Try this download again later.',
      );
      return;
    }
    _rateLimitRetries[id] = attempts;
    _replace(
      id,
      (task) => task.copyWith(
        status: DownloadStatus.queued,
        progress: const DownloadProgress(
          stage: DownloadStage.starting,
          message: 'YouTube rate limit · will retry automatically',
        ),
        clearError: true,
      ),
    );
  }

  void _release(String id) {
    _inFlight.remove(id);
    if (_youtubeInFlight == id) _youtubeInFlight = null;
    _pump();
  }

  DownloadJob _jobFor(DownloadTask task, String directory) {
    return DownloadJob(
      url: task.url,
      taskId: task.id,
      formatSelector: task.preset.formatSelector,
      outputTemplate: DownloadPaths.outputTemplate(
        directory,
        playlist: task.playlist,
      ),
      playlist: task.playlist,
      extraArguments: [...task.preset.extraArguments, ...task.extraArguments],
    );
  }

  void _fail(String id, String message) {
    _rateLimitRetries.remove(id);
    _replace(
      id,
      (task) => task.copyWith(status: DownloadStatus.failed, error: message),
    );
  }

  void _replace(String id, DownloadTask Function(DownloadTask) update) {
    if (_disposed) return;
    final index = state.tasks.indexWhere((task) => task.id == id);
    if (index == -1) return;
    final tasks = [...state.tasks];
    final updated = update(tasks[index]);
    tasks[index] = updated;
    _set(state.copyWith(tasks: tasks));
  }

  void _set(DownloadQueueState next) {
    if (_disposed) return;
    // Save lifecycle changes, not every progress tick.
    final changed =
        state.tasks.length != next.tasks.length ||
        List.generate(next.tasks.length, (index) => index).any((index) {
          final before = state.tasks[index];
          final after = next.tasks[index];
          return before.id != after.id ||
              before.status != after.status ||
              before.filePath != after.filePath;
        });
    state = next;
    if (changed) _persistHistory();
  }

  static String _messageFor(Object error) {
    if (error is EngineException) return error.message;
    return 'Something went wrong while saving that tape.';
  }

  /// Turns raw yt-dlp stderr into something the user can act on.
  static String _downloadErrorMessage(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return 'The tape stopped before it finished.';
    }
    if (YouTubeBotCheckException.matches(raw)) {
      return const YouTubeBotCheckException().message;
    }
    if (YouTubeRateLimitException.matches(raw)) {
      return const YouTubeRateLimitException().message;
    }
    return raw;
  }
}

final downloadQueueProvider =
    NotifierProvider<DownloadQueue, DownloadQueueState>(DownloadQueue.new);
