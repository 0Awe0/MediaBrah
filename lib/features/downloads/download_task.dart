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
    this.fetchLyrics = false,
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
  final bool fetchLyrics;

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
      fetchLyrics: fetchLyrics,
    );
  }

  /// Serialises a task for history and restart recovery.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'url': url.toString(),
    'title': title,
    'thumbnailUrl': thumbnailUrl,
    'channel': channel,
    'durationSeconds': duration?.inSeconds,
    'playlist': playlist,
    'preset': preset.id,
    'createdAt': createdAt.toIso8601String(),
    'status': status.name,
    'filePath': filePath,
    'error': error,
    'extraArguments': extraArguments,
    'fetchLyrics': fetchLyrics,
    if (status == DownloadStatus.completed && progress.message != null)
      'completionMessage': progress.message,
  };

  /// Restores a history entry. Unreadable or unknown entries are skipped by the
  /// queue rather than crashing startup.
  static DownloadTask? fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final url = Uri.tryParse(json['url'] as String? ?? '');
    final title = json['title'];
    if (id is! String ||
        id.isEmpty ||
        url == null ||
        !url.hasAuthority ||
        (url.scheme != 'https' && url.scheme != 'http') ||
        title is! String) {
      return null;
    }
    final status = DownloadStatus.values
        .where((value) => value.name == json['status'])
        .firstOrNull;
    if (status == null) return null;
    final restoredStatus = _isFinished(status) ? status : DownloadStatus.paused;

    return DownloadTask(
      id: id,
      url: url,
      title: title,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      channel: json['channel'] as String? ?? 'Unknown channel',
      duration: switch (json['durationSeconds']) {
        final num value when value > 0 => Duration(seconds: value.toInt()),
        _ => null,
      },
      playlist: json['playlist'] as bool? ?? false,
      preset: DownloadPreset.byId(json['preset'] as String? ?? ''),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      status: restoredStatus,
      progress: DownloadProgress(
        stage: status == DownloadStatus.completed
            ? DownloadStage.completed
            : DownloadStage.starting,
        fraction: status == DownloadStatus.completed ? 1 : null,
        message: status == DownloadStatus.completed
            ? json['completionMessage'] as String?
            : !_isFinished(status)
            ? 'Restored after restart — resume when ready.'
            : null,
      ),
      filePath: json['filePath'] as String?,
      error: json['error'] as String?,
      extraArguments:
          (json['extraArguments'] as List?)?.whereType<String>().toList() ??
          const <String>[],
      fetchLyrics: json['fetchLyrics'] == true,
    );
  }

  static bool _isFinished(DownloadStatus status) =>
      status == DownloadStatus.completed ||
      status == DownloadStatus.failed ||
      status == DownloadStatus.cancelled;

  @override
  String toString() => 'DownloadTask($id, $title, $status)';
}
