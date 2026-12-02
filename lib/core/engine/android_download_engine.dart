import 'dart:async';
import 'dart:io';

import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'download_engine.dart';
import 'download_job.dart';
import 'media_metadata.dart';

/// Android implementation using youtube_explode_dart for YouTube URLs.
///
/// Supports YouTube video/audio extraction and direct media URLs.
/// For other platforms, falls back to UnavailableEngine.
class AndroidDownloadEngine implements DownloadEngine {
  AndroidDownloadEngine();

  final YoutubeExplode _yt = YoutubeExplode();

  @override
  Future<String> version() async => 'youtube_explode_dart 3.1.0';

  @override
  Future<String> updateEngine() async {
    return 'Using youtube_explode_dart (pure Dart, no native update needed)';
  }

  @override
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false}) async {
    if (_isYouTube(url)) {
      return _fetchYouTubeMetadata(url, playlist: playlist);
    }
    if (_isDirectMediaUrl(url)) {
      return _fetchDirectMediaMetadata(url);
    }
    throw EngineException(
      'This site is not supported on Android yet. '
      'YouTube and direct media URLs work; other sites need the Windows engine.',
    );
  }

  @override
  Future<DownloadSession> startDownload(DownloadJob job) async {
    if (_isYouTube(job.url)) {
      return _AndroidYouTubeSession(job, _yt);
    }
    if (_isDirectMediaUrl(job.url)) {
      return _AndroidDirectSession(job);
    }
    throw EngineException('Unsupported URL for download on Android');
  }

  bool _isYouTube(Uri url) =>
      url.host.contains('youtube.com') || url.host.contains('youtu.be');

  bool _isDirectMediaUrl(Uri url) {
    final path = url.path.toLowerCase();
    return path.endsWith('.mp3') ||
        path.endsWith('.m4a') ||
        path.endsWith('.aac') ||
        path.endsWith('.flac') ||
        path.endsWith('.ogg') ||
        path.endsWith('.opus') ||
        path.endsWith('.mp4') ||
        path.endsWith('.mkv') ||
        path.endsWith('.webm');
  }

  Future<MediaMetadata> _fetchYouTubeMetadata(
    Uri url, {
    bool playlist = false,
  }) async {
    try {
      if (playlist) {
        final playlistId = _extractPlaylistId(url);
        if (playlistId == null)
          throw EngineException('Invalid YouTube playlist URL');
        final playlistInfo = await _yt.playlists.get(playlistId);
        final entries = <MediaMetadata>[];

        await for (final video in _yt.playlists.getVideos(playlistId)) {
          final manifest = await _yt.videos.streamsClient.getManifest(
            video.id.value,
          );
          final audioFormat =
              manifest.audioOnly
                  .where((f) => f.container == StreamContainer.mp4)
                  .toList()
                ..sort(
                  (a, b) => b.bitrate.bitsPerSecond.compareTo(
                    a.bitrate.bitsPerSecond,
                  ),
                );

          final videoFormat =
              manifest.muxed
                  .where((f) => f.container == StreamContainer.mp4)
                  .toList()
                ..sort(
                  (a, b) => b.bitrate.bitsPerSecond.compareTo(
                    a.bitrate.bitsPerSecond,
                  ),
                );

          entries.add(
            MediaMetadata(
              id: video.id.value,
              title: video.title,
              uploader: video.author,
              channel: video.author,
              description: video.description,
              thumbnailUrl: video.thumbnails.highResUrl,
              webpageUrl: Uri.parse('https://youtu.be/${video.id.value}'),
              duration: video.duration,
              isLive: video.isLive,
              formats: [
                if (audioFormat.isNotEmpty)
                  MediaFormat(
                    formatId: 'audio_${audioFormat.first.bitrate}',
                    ext: 'm4a',
                    audioCodec: audioFormat.first.audioCodec,
                    audioBitrate: audioFormat.first.bitrate.bitsPerSecond
                        .toDouble(),
                  ),
                if (videoFormat.isNotEmpty)
                  MediaFormat(
                    formatId: 'video_${videoFormat.first.qualityLabel}p',
                    ext: 'mp4',
                    videoCodec: videoFormat.first.videoCodec,
                    bitrate: videoFormat.first.bitrate.bitsPerSecond.toDouble(),
                  ),
              ],
              entries: const [],
            ),
          );
        }

        return MediaMetadata(
          id: playlistId,
          title: playlistInfo.title,
          channel: playlistInfo.author,
          thumbnailUrl: playlistInfo.thumbnails?.highResUrl,
          webpageUrl: url,
          entries: entries,
        );
      } else {
        final videoId = _extractVideoId(url);
        if (videoId == null) throw EngineException('Invalid YouTube video URL');

        final video = await _yt.videos.get(videoId);
        final manifest = await _yt.videos.streamsClient.getManifest(videoId);

        final audioFormats =
            manifest.audioOnly
                .where((f) => f.container == StreamContainer.mp4)
                .toList()
              ..sort(
                (a, b) =>
                    b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
              );
        final videoFormats =
            manifest.muxed
                .where((f) => f.container == StreamContainer.mp4)
                .toList()
              ..sort(
                (a, b) =>
                    b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
              );

        return MediaMetadata(
          id: videoId,
          title: video.title,
          uploader: video.author,
          channel: video.author,
          description: video.description,
          thumbnailUrl: video.thumbnails.highResUrl,
          webpageUrl: url,
          duration: video.duration,
          isLive: video.isLive,
          formats: [
            ...audioFormats.map(
              (f) => MediaFormat(
                formatId: 'audio_${f.bitrate}',
                ext: 'm4a',
                audioCodec: f.audioCodec,
                audioBitrate: f.bitrate.bitsPerSecond.toDouble(),
              ),
            ),
            ...videoFormats.map(
              (f) => MediaFormat(
                formatId: 'video_${f.qualityLabel}p',
                ext: 'mp4',
                videoCodec: f.videoCodec,
                bitrate: f.bitrate.bitsPerSecond.toDouble(),
              ),
            ),
          ],
          entries: const [],
        );
      }
    } on YoutubeExplodeException catch (e) {
      throw EngineException('YouTube error: ${e.message}');
    } catch (e) {
      throw EngineException('Failed to fetch YouTube metadata: $e');
    }
  }

  Future<MediaMetadata> _fetchDirectMediaMetadata(Uri url) async {
    try {
      final client = HttpClient();
      final request = await client.getUrl(url);
      request.followRedirects = true;
      final response = await request.close();

      if (response.statusCode != 200) {
        throw EngineException('Failed to fetch: HTTP ${response.statusCode}');
      }

      final contentType = response.headers.contentType?.mimeType ?? '';
      final isAudio = contentType.startsWith('audio/');

      return MediaMetadata(
        id: url.toString(),
        title: Uri.decodeComponent(url.pathSegments.last),
        thumbnailUrl: null,
        webpageUrl: url,
        duration: null,
        formats: [
          MediaFormat(
            formatId: 'direct',
            ext: isAudio ? 'mp3' : 'mp4',
            audioCodec: isAudio ? 'mp3' : null,
            videoCodec: isAudio ? null : 'h264',
            bitrate: null,
          ),
        ],
        entries: const [],
      );
    } catch (e) {
      throw EngineException('Failed to fetch direct URL metadata: $e');
    }
  }

  String? _extractVideoId(Uri url) {
    if (url.host.contains('youtu.be')) {
      return url.pathSegments.firstOrNull;
    }
    if (url.host.contains('youtube.com')) {
      return url.queryParameters['v'];
    }
    return null;
  }

  String? _extractPlaylistId(Uri url) {
    if (url.host.contains('youtube.com')) {
      return url.queryParameters['list'];
    }
    return null;
  }
}

/// YouTube download session using youtube_explode_dart.
class _AndroidYouTubeSession implements DownloadSession {
  _AndroidYouTubeSession(this.job, this.yt) {
    _controller = StreamController<DownloadProgress>.broadcast();
    _done = _download();
  }

  final DownloadJob job;
  final YoutubeExplode yt;
  late final StreamController<DownloadProgress> _controller;
  late final Future<DownloadResult> _done;

  @override
  Stream<DownloadProgress> get progress => _controller.stream;

  @override
  Future<DownloadResult> get done => _done;

  @override
  Future<void> stop() async {
    await _controller.close();
  }

  Future<DownloadResult> _download() async {
    // Retry once on 403 by re-fetching manifest (stream URLs expire)
    for (int attempt = 1; attempt <= 2; attempt++) {
      try {
        final videoId = _extractVideoId(job.url);
        if (videoId == null) {
          return DownloadResult(exitCode: 1, error: 'Invalid YouTube URL');
        }

        final video = await yt.videos.get(videoId);
        final manifest = await yt.videos.streamsClient.getManifest(videoId);

        // Determine audio vs video from extraArguments (--extract-audio indicates audio)
        // or from formatSelector (audio presets use 'ba' prefix)
        final isAudio =
            job.extraArguments.contains('--extract-audio') ||
            job.formatSelector.trim().startsWith('ba');

        // Select format based on preset
        StreamInfo? selectedStream;
        if (isAudio) {
          final audioStreams =
              manifest.audioOnly
                  .where((f) => f.container == StreamContainer.mp4)
                  .toList()
                ..sort(
                  (a, b) => b.bitrate.bitsPerSecond.compareTo(
                    a.bitrate.bitsPerSecond,
                  ),
                );
          selectedStream = audioStreams.firstOrNull;
        } else {
          final videoStreams =
              manifest.muxed
                  .where((f) => f.container == StreamContainer.mp4)
                  .toList()
                ..sort(
                  (a, b) => b.bitrate.bitsPerSecond.compareTo(
                    a.bitrate.bitsPerSecond,
                  ),
                );
          selectedStream = videoStreams.firstOrNull;
        }

        if (selectedStream == null) {
          return DownloadResult(exitCode: 1, error: 'No suitable stream found');
        }

        // Get direct URL
        final ext = isAudio ? 'm4a' : 'mp4';
        final safeTitle = video.title.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
        final fileName = '$safeTitle.$ext';

        // Use the output template directory
        final templateDir = job.outputTemplate.replaceAll(
          RegExp(r'%\(.*?\)'),
          '',
        );
        final filePath = '$templateDir$fileName';

        // Ensure directory exists
        final dir = File(filePath).parent;
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }

        // Download using HttpClient with progress
        final client = HttpClient();
        final request = await client.getUrl(selectedStream.url);
        request.followRedirects = true;
        final response = await request.close();

        if (response.statusCode == 403 && attempt == 1) {
          // Stream URL expired - retry with fresh manifest
          await response.drain();
          client.close();
          continue;
        }

        if (response.statusCode != 200) {
          String errorMsg = 'Download failed: HTTP ${response.statusCode}';
          if (response.statusCode == 403) {
            errorMsg +=
                '\n\nThis usually means:\n'
                '• Video is age-restricted, private, or members-only\n'
                '• Geo-blocked in your region\n'
                '• Copyright/DRM protection\n'
                '• Stream URL expired (retried once)\n\n'
                'Try the Windows version (uses yt-dlp with cookies) for better success.';
          }
          return DownloadResult(exitCode: response.statusCode, error: errorMsg);
        }

        final totalBytes = response.contentLength > 0
            ? response.contentLength
            : null;
        var downloadedBytes = 0;

        final file = File(filePath);
        final sink = file.openWrite();

        await for (final chunk in response) {
          downloadedBytes += chunk.length;
          sink.add(chunk);

          if (totalBytes != null) {
            _controller.add(
              DownloadProgress(
                stage: DownloadStage.downloading,
                fraction: downloadedBytes / totalBytes,
                downloadedBytes: downloadedBytes,
                totalBytes: totalBytes,
                speed: 0,
              ),
            );
          }
        }

        await sink.flush();
        await sink.close();

        _controller.add(
          DownloadProgress(
            stage: DownloadStage.completed,
            fraction: 1.0,
            downloadedBytes: downloadedBytes,
            totalBytes: totalBytes ?? downloadedBytes,
          ),
        );

        return DownloadResult(exitCode: 0, filePath: filePath);
      } catch (e) {
        if (attempt == 2) {
          return DownloadResult(exitCode: 1, error: e.toString());
        }
        // On first attempt, retry on any exception
      } finally {
        if (attempt == 2) {
          await _controller.close();
        }
      }
    }
    // Should not reach here, but satisfy analyzer
    await _controller.close();
    return DownloadResult(exitCode: 1, error: 'Download failed after retry');
  }

  String? _extractVideoId(Uri url) {
    if (url.host.contains('youtu.be')) {
      return url.pathSegments.firstOrNull;
    }
    if (url.host.contains('youtube.com')) {
      return url.queryParameters['v'];
    }
    return null;
  }
}

/// Direct media URL download session.
class _AndroidDirectSession implements DownloadSession {
  _AndroidDirectSession(this.job) {
    _controller = StreamController<DownloadProgress>.broadcast();
    _done = _download();
  }

  final DownloadJob job;
  late final StreamController<DownloadProgress> _controller;
  late final Future<DownloadResult> _done;

  @override
  Stream<DownloadProgress> get progress => _controller.stream;

  @override
  Future<DownloadResult> get done => _done;

  @override
  Future<void> stop() async {
    await _controller.close();
  }

  Future<DownloadResult> _download() async {
    // Retry once on 403/404 (some hosts serve fresh URLs on retry)
    for (int attempt = 1; attempt <= 2; attempt++) {
      try {
        final client = HttpClient();
        final request = await client.getUrl(job.url);
        request.followRedirects = true;
        final response = await request.close();

        if (response.statusCode == 403 && attempt == 1) {
          await response.drain();
          client.close();
          continue;
        }

        if (response.statusCode != 200) {
          String errorMsg = 'Download failed: HTTP ${response.statusCode}';
          if (response.statusCode == 403) {
            errorMsg +=
                '\n\nServer returned 403 Forbidden.\n'
                '• File may require authentication/cookies\n'
                '• Link may be expired or region-locked\n'
                '• Try opening the URL in a browser first';
          }
          return DownloadResult(exitCode: response.statusCode, error: errorMsg);
        }

        final totalBytes = response.contentLength > 0
            ? response.contentLength
            : null;
        var downloadedBytes = 0;

        final fileName = Uri.decodeComponent(job.url.pathSegments.last);
        final templateDir = job.outputTemplate.replaceAll(
          RegExp(r'%\(.*?\)'),
          '',
        );
        final filePath = '$templateDir$fileName';

        // Ensure directory exists
        final dir = File(filePath).parent;
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }

        final file = File(filePath);
        final sink = file.openWrite();

        await for (final chunk in response) {
          downloadedBytes += chunk.length;
          sink.add(chunk);

          if (totalBytes != null) {
            _controller.add(
              DownloadProgress(
                stage: DownloadStage.downloading,
                fraction: downloadedBytes / totalBytes,
                downloadedBytes: downloadedBytes,
                totalBytes: totalBytes,
                speed: 0,
              ),
            );
          }
        }

        await sink.flush();
        await sink.close();

        _controller.add(
          DownloadProgress(
            stage: DownloadStage.completed,
            fraction: 1.0,
            downloadedBytes: downloadedBytes,
            totalBytes: totalBytes ?? downloadedBytes,
          ),
        );

        return DownloadResult(exitCode: 0, filePath: filePath);
      } catch (e) {
        if (attempt == 2) {
          return DownloadResult(exitCode: 1, error: e.toString());
        }
      } finally {
        if (attempt == 2) {
          await _controller.close();
        }
      }
    }
    await _controller.close();
    return DownloadResult(exitCode: 1, error: 'Download failed after retry');
  }
}
