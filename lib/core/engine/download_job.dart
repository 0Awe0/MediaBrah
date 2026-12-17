import 'package:material_ui/material_ui.dart';

/// Which part of the pipeline a download is in.
enum DownloadStage { starting, downloading, processing, completed }

/// A progress tick from the engine. Values are null when the engine has not
/// reported them yet (for example, size is unknown for live streams).
@immutable
class DownloadProgress {
  const DownloadProgress({
    this.stage = DownloadStage.downloading,
    this.fraction,
    this.downloadedBytes,
    this.totalBytes,
    this.speed,
    this.eta,
    this.filePath,
    this.message,
  });

  final DownloadStage stage;

  /// 0.0 – 1.0.
  final double? fraction;
  final int? downloadedBytes;
  final int? totalBytes;

  /// Bytes per second.
  final double? speed;
  final Duration? eta;

  /// Destination file reported by the engine, including during download.
  final String? filePath;
  final String? message;

  @override
  String toString() =>
      'DownloadProgress($stage, $fraction, $downloadedBytes/$totalBytes)';
}

/// Everything the engine needs to start one download.
@immutable
class DownloadJob {
  const DownloadJob({
    required this.url,
    required this.formatSelector,
    required this.outputTemplate,
    this.taskId,
    this.playlist = false,
    this.extraArguments = const <String>[],
  });

  final Uri url;

  /// Stable queue identity for engines that keep partial files between attempts.
  final String? taskId;

  /// yt-dlp format expression, e.g. `bv*+ba/b` or `137+140`.
  final String formatSelector;

  /// yt-dlp output template. Relative paths resolve against the process cwd.
  final String outputTemplate;

  /// Keep every entry when the URL points at a playlist.
  final bool playlist;

  /// Converter flags added in Step 3 (audio extraction, trimming, subtitles).
  final List<String> extraArguments;

  @override
  String toString() => 'DownloadJob($url, $formatSelector)';
}

/// How a download ended.
@immutable
class DownloadResult {
  const DownloadResult({
    required this.exitCode,
    this.filePath,
    this.error,
    this.stopped = false,
    this.rateLimited = false,
    this.warning,
  });

  final int exitCode;
  final String? filePath;
  final String? error;

  /// True when the queue paused or cancelled the task on purpose.
  final bool stopped;
  final bool rateLimited;
  final String? warning;

  bool get isSuccess => !stopped && exitCode == 0;

  @override
  String toString() =>
      'DownloadResult(exitCode: $exitCode, stopped: $stopped, file: $filePath)';
}

/// A running download. The queue listens to [progress] and awaits [done].
abstract interface class DownloadSession {
  Stream<DownloadProgress> get progress;
  Future<DownloadResult> get done;

  /// Stops the engine process. Partial files stay on disk so a later resume
  /// can continue where this left off.
  Future<void> stop();
}
