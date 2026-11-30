import 'media_metadata.dart';

/// A failure reported by the bundled yt-dlp process. [details] keeps the last
/// lines of stderr so the UI can show something more useful than "failed".
class EngineException implements Exception {
  const EngineException(this.message, {this.details});

  final String message;
  final String? details;

  @override
  String toString() => 'EngineException: $message';
}

/// The extraction engine behind MediaBrah. Windows runs the bundled yt-dlp
/// binary; Android talks to the same tool through a Kotlin bridge.
abstract interface class DownloadEngine {
  /// The yt-dlp version string, shown in settings and used by the updater.
  Future<String> version();

  /// Fetches metadata for [url] without downloading the media.
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false});
}
