import 'package:material_ui/material_ui.dart';

import '../../core/engine/download_job.dart';
import 'download_presets.dart';

/// Where a task sits in the queue.
enum DownloadStatus { queued, running, paused, completed, failed, cancelled }

/// One tape in the download queue. Immutable so the UI can diff cheaply.
@immutable
class DownloadTask {
  const DownloadTask({
    required this.id,
    required this.url,
    required this.title,
    required this.preset,
    required this.createdAt,
    this.thumbnailUrl,
    this.channel = 'Unknown channel',
    this.duration,
    this.playlist = false,
    this.status = DownloadStatus.queued,
    this.progress = const DownloadProgress(stage: DownloadStage.starting),
    this.filePath,
    this.error,
    this.extraArguments = const <String>[],
  });

  final String id;
  final Uri url;
  final String title;
  final String? thumbnailUrl;
  final String channel;
  final Duration? duration;
  final bool playlist;
  final DownloadPreset preset;
  final DateTime createdAt;
  final DownloadStatus status;
  final DownloadProgress progress;
  final String? filePath;
  final String? error;

  /// Trimming, subtitles and other per-job flags added later in Step 2.
  final List<String> extraArguments;

  DownloadKind get kind => preset.kind;
  bool get isAudio => preset.isAudio;
  bool get isRunning => status == DownloadStatus.running;
  bool get isQueued => status == DownloadStatus.queued;
  bool get isPaused => status == DownloadStatus.paused;

  bool get isFinished =>
      status == DownloadStatus.completed ||
      status == DownloadStatus.failed ||
      status == DownloadStatus.cancelled;

  bool get canPause => isRunning || isQueued;
  bool get canResume => isPaused;
  bool get canCancel => !isFinished;
  bool get canRetry =>
      status == DownloadStatus.failed || status == DownloadStatus.cancelled;

  double? get fraction => progress.fraction;

  DownloadTask copyWith({
    String? title,
    String? thumbnailUrl,
    String? channel,
    DownloadStatus? status,
    DownloadProgress? progress,
    String? filePath,
    String? error,
    List<String>? extraArguments,
    bool clearError = false,
    bool clearFilePath = false,
  }) {
    return DownloadTask(
      id: id,
      url: url,
      title: title ?? this.title,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      channel: channel ?? this.channel,
      duration: duration,
      playlist: playlist,
      preset: preset,
      createdAt: createdAt,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      filePath: clearFilePath ? null : (filePath ?? this.filePath),
      error: clearError ? null : (error ?? this.error),
      extraArguments: extraArguments ?? this.extraArguments,
    );
  }

  @override
  String toString() => 'DownloadTask($id, $title, $status)';
}
