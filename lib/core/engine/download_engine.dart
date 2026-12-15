import 'download_job.dart';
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

class YouTubeRateLimitException extends EngineException {
  const YouTubeRateLimitException()
    : super(
        'YouTube is limiting requests. Let the queue cool down before trying again.',
      );

  static bool matches(String? message) =>
      message != null &&
      RegExp(
        r'\b(?:HTTP(?: Error)? 429|too many requests|rate limit(?:ing|ed)?)\b',
        caseSensitive: false,
      ).hasMatch(message);
}

/// YouTube asked for a sign-in check ("confirm you're not a bot").
///
/// This is not a rate limit and retrying straight away makes it worse. It is
/// common on VPN, datacenter and heavily used networks.
class YouTubeBotCheckException extends EngineException {
  const YouTubeBotCheckException()
    : super(
        'YouTube is asking for a sign-in check on this network. Turn off any '
        'VPN, wait a few minutes, then try again. MediaBrah cannot sign in to '
        'YouTube.',
      );

  static bool matches(String? message) =>
      message != null &&
      RegExp(
        r'sign in to confirm|confirm you.{0,3}re not a bot',
        caseSensitive: false,
        dotAll: true,
      ).hasMatch(message);
}

/// The extraction engine behind MediaBrah. Windows runs the bundled yt-dlp
/// binary; Android talks to the same tool through a Kotlin bridge.
abstract interface class DownloadEngine {
  /// The yt-dlp version string, shown in settings and used by the updater.
  Future<String> version();

  /// Attempts to update the bundled yt-dlp engine. Returns a human-readable
  /// result string. Platforms without an updater throw [EngineException].
  Future<String> updateEngine();

  /// Fetches metadata for [url] without downloading the media.
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false});

  /// Starts a download and returns a session the queue can watch and stop.
  Future<DownloadSession> startDownload(DownloadJob job);
}

/// Placeholder for platforms whose native bridge is not wired up yet. It
/// keeps the rest of the app runnable and explains the problem when used.
class UnavailableEngine implements DownloadEngine {
  const UnavailableEngine(this.message);

  final String message;

  @override
  Future<String> version() async => throw EngineException(message);

  @override
  Future<String> updateEngine() async => throw EngineException(message);

  @override
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false}) async =>
      throw EngineException(message);

  @override
  Future<DownloadSession> startDownload(DownloadJob job) async =>
      throw EngineException(message);
}
