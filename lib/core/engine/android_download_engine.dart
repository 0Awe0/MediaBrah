import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../links/media_link.dart';
import 'download_engine.dart';
import 'download_extras.dart';
import 'download_job.dart';
import 'download_paths.dart';
import 'media_metadata.dart';
import 'mobile_ffmpeg.dart';
import '../subtitles/subtitle_parser.dart';
import '../subtitles/subtitle_writer.dart';

/// Android downloader for YouTube and direct media URLs.
///
/// Supports YouTube video/audio extraction and direct media URLs. Audio is
/// transcoded with FFmpeg Kit so the MP3 preset produces a real `.mp3` file.
/// For other platforms, falls back to UnavailableEngine.
class AndroidDownloadEngine implements DownloadEngine {
  AndroidDownloadEngine({YoutubeExplode? youtube, this.prepareYouTubeEngine})
    : _yt = youtube ?? YoutubeExplode();

  final YoutubeExplode _yt;
  final Future<DownloadEngine> Function()? prepareYouTubeEngine;

  @override
  Future<String> version() async {
    final prepare = prepareYouTubeEngine;
    if (prepare == null) return 'youtube_explode_dart 3.1.0';
    return (await prepare()).version();
  }

  @override
  Future<String> updateEngine() async {
    if (prepareYouTubeEngine != null) {
      return 'The Android download engine updates with the app.';
    }
    return 'Using youtube_explode_dart (pure Dart, no native update needed)';
  }

  @override
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false}) async {
    if (_isYouTube(url)) {
      final prepare = prepareYouTubeEngine;
      if (prepare != null) {
        return (await prepare()).fetchMetadata(url, playlist: playlist);
      }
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
    // Reject malformed restored jobs before opening a network connection.
    clipRangeFrom(job.extraArguments);
    try {
      await DownloadPaths.checkWritableDirectory(
        _baseDirectory(job.outputTemplate),
      );
    } on FileSystemException {
      throw const EngineException(
        'The download folder is unavailable. Reinsert the SD card or choose '
        'another download folder in Settings, then retry.',
      );
    }
    if (_isYouTube(job.url)) {
      final prepare = prepareYouTubeEngine;
      if (prepare != null) {
        final audio = _isAudioJob(job);
        final taskId = job.taskId?.replaceAll(RegExp(r'[^a-zA-Z0-9-]'), '');
        final suffix = taskId == null || taskId.isEmpty ? '%(id)s' : taskId;
        return (await prepare()).startDownload(
          DownloadJob(
            url: job.url,
            formatSelector: job.formatSelector,
            outputTemplate: job.outputTemplate.replaceFirst(
              '.%(ext)s',
              ' [$suffix].%(ext)s',
            ),
            playlist: job.playlist,
            extraArguments: [
              '--no-overwrites',
              if (audio && !job.extraArguments.contains('--extract-audio'))
                '--extract-audio',
              if (!audio) ...[
                if (job.formatSelector != smallestVideoSelector) ...[
                  '--format-sort',
                  'res,vcodec:h264,vcodec:vp9,hdr:0,fps,acodec:aac',
                ],
                '--merge-output-format',
                'mp4',
                '--remux-video',
                'mp4',
              ],
              ...job.extraArguments,
            ],
          ),
        );
      }
      // Each session owns its client so pause/cancel can close the sockets
      // without affecting other queued downloads.
      return _AndroidYouTubeSession(job, YoutubeExplode());
    }
    if (_isDirectMediaUrl(job.url)) {
      return _AndroidDirectSession(job);
    }
    throw EngineException('Unsupported URL for download on Android');
  }

  bool _isYouTube(Uri url) => MediaLinkParser.isYouTubeHost(url.host);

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
        if (playlistId == null) {
          throw EngineException('Invalid YouTube playlist URL');
        }
        final playlistInfo = await _yt.playlists.get(playlistId);
        final entries = <MediaMetadata>[];

        await for (final video in _yt.playlists.getVideos(playlistId)) {
          if (entries.isNotEmpty) {
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          final manifest = await _inspectManifest(video.id.value);
          final audioFormat = manifest == null
              ? null
              : _bestAudioStream(manifest);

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
              downloadUnavailableReason: manifest == null
                  ? _missingYouTubeStreamMessage
                  : null,
              formats: [
                if (audioFormat != null)
                  MediaFormat(
                    formatId: 'audio_${audioFormat.bitrate}',
                    ext: _audioExtension(audioFormat.container),
                    audioCodec: audioFormat.audioCodec,
                    audioBitrate: audioFormat.bitrate.bitsPerSecond.toDouble(),
                  ),
                if (manifest != null)
                  ..._videoChoices(manifest).map(_videoFormat),
              ],
              entries: const [],
            ),
          );
        }

        return MediaMetadata(
          id: playlistId,
          title: playlistInfo.title,
          channel: playlistInfo.author,
          thumbnailUrl: playlistInfo.thumbnails.highResUrl,
          webpageUrl: url,
          entries: entries,
        );
      } else {
        final videoId = _extractVideoId(url);
        if (videoId == null) throw EngineException('Invalid YouTube video URL');

        final video = await _yt.videos.get(videoId);
        final manifest = await _inspectManifest(videoId);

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
          downloadUnavailableReason: manifest == null
              ? _missingYouTubeStreamMessage
              : null,
          formats: [
            if (manifest != null) ...[
              for (final f in _audioStreams(manifest))
                MediaFormat(
                  formatId: 'audio_${f.bitrate}',
                  ext: _audioExtension(f.container),
                  audioCodec: f.audioCodec,
                  audioBitrate: f.bitrate.bitsPerSecond.toDouble(),
                ),
              ..._videoChoices(manifest).map(_videoFormat),
            ],
          ],
          entries: const [],
        );
      }
    } on YouTubeRateLimitException {
      rethrow;
    } on RequestLimitExceededException {
      throw const YouTubeRateLimitException();
    } on YoutubeExplodeException catch (e) {
      if (YouTubeRateLimitException.matches(e.message)) {
        throw const YouTubeRateLimitException();
      }
      throw EngineException('YouTube error: ${e.message}');
    } catch (e) {
      throw EngineException('Failed to fetch YouTube metadata: $e');
    }
  }

  Future<StreamManifest?> _inspectManifest(String videoId) async {
    final client = _yt.videos.streamsClient;
    try {
      return await client.getManifest(
        videoId,
        ytClients: [YoutubeApiClient.androidSdkless],
      );
    } catch (error) {
      if (_isYouTubeRateLimited(error)) {
        throw const YouTubeRateLimitException();
      }
    }
    try {
      return await client.getManifest(
        videoId,
        ytClients: [YoutubeApiClient.tv],
      );
    } on ArgumentError catch (error) {
      // The extractor can fail its stream check when YouTube gives it a
      // hostless media URI. The video details are still valid in this case.
      if (_isMissingYouTubeStreamUrl(error)) return null;
      rethrow;
    }
  }

  Future<MediaMetadata> _fetchDirectMediaMetadata(Uri url) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(url);
      request.followRedirects = true;
      final response = await request.close();

      if (response.statusCode != 200) {
        throw EngineException('Failed to fetch: HTTP ${response.statusCode}');
      }
      // Only the headers are needed; abort the body instead of downloading
      // the whole file just to inspect it.
      await response.listen(null, onError: (_) {}).cancel();

      final contentType = response.headers.contentType?.mimeType ?? '';
      final isAudio = contentType.startsWith('audio/');
      final ext = p.extension(url.path).replaceFirst('.', '').toLowerCase();
      final segments = url.pathSegments
          .where((segment) => segment.isNotEmpty)
          .toList();
      final name = segments.isEmpty ? url.host : segments.last;

      return MediaMetadata(
        id: url.toString(),
        title: name.trim().isEmpty ? url.toString() : name,
        thumbnailUrl: null,
        webpageUrl: url,
        duration: null,
        formats: [
          MediaFormat(
            formatId: 'direct',
            ext: ext.isEmpty ? (isAudio ? 'mp3' : 'mp4') : ext,
            audioCodec: isAudio ? ext : null,
            videoCodec: isAudio ? null : ext,
            bitrate: null,
          ),
        ],
        entries: const [],
      );
    } catch (e) {
      throw EngineException('Failed to fetch direct URL metadata: $e');
    } finally {
      client.close();
    }
  }

  String? _extractVideoId(Uri url) {
    final host = url.host.toLowerCase();
    if (host == 'youtu.be' || host.endsWith('.youtu.be')) {
      return url.pathSegments
          .where((segment) => segment.isNotEmpty)
          .firstOrNull;
    }
    if (host == 'youtube.com' || host.endsWith('.youtube.com')) {
      final v = url.queryParameters['v'];
      if (v != null && v.isNotEmpty) return v;
      final segments = url.pathSegments
          .where((segment) => segment.isNotEmpty)
          .toList();
      if (segments.length >= 2 &&
          const {'shorts', 'live', 'embed'}.contains(segments.first)) {
        return segments[1];
      }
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

/// Audio streams that can be saved or transcoded on Android (MP4/AAC and
/// WebM/Opus are both supported by FFmpeg Kit).
List<AudioOnlyStreamInfo> _audioStreams(StreamManifest manifest) {
  return manifest.audioOnly
      .where(
        (stream) =>
            stream.container == StreamContainer.mp4 ||
            stream.container == StreamContainer.webM,
      )
      .toList()
    ..sort(
      (a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
    );
}

Iterable<MuxedStreamInfo> _muxedStreams(StreamManifest manifest) =>
    manifest.muxed.where((stream) => stream.container == StreamContainer.mp4);

int _resolution(VideoStreamInfo stream) =>
    math.min(stream.videoResolution.width, stream.videoResolution.height);

typedef AndroidVideoChoice = ({
  VideoStreamInfo video,
  AudioOnlyStreamInfo? audio,
});

Iterable<AndroidVideoChoice> _videoChoices(StreamManifest manifest) sync* {
  for (final video in _muxedStreams(manifest)) {
    yield (video: video, audio: null);
  }
  final audioChoices = _audioStreams(manifest)
      .where(
        (stream) =>
            stream.container == StreamContainer.mp4 &&
            (stream.audioCodec == 'aac' ||
                stream.audioCodec.toLowerCase().startsWith('mp4a')),
      )
      .toList();
  final audio =
      audioChoices
          .where((stream) => stream.audioTrack?.audioIsDefault == true)
          .firstOrNull ??
      audioChoices.firstOrNull;
  if (audio == null) return;
  for (final video in manifest.videoOnly) {
    if (video.container == StreamContainer.mp4) {
      yield (video: video, audio: audio);
    }
  }
}

MediaFormat _videoFormat(AndroidVideoChoice choice) {
  final stream = choice.video;
  return MediaFormat(
    formatId: 'video_${stream.tag}',
    ext: 'mp4',
    height: _resolution(stream),
    fps: stream.framerate.framesPerSecond.toDouble(),
    videoCodec: stream.videoCodec,
    audioCodec:
        choice.audio?.audioCodec ??
        (stream is MuxedStreamInfo ? stream.audioCodec : null),
    bitrate: stream.bitrate.bitsPerSecond / 1000,
  );
}

int _choiceSize(AndroidVideoChoice choice) {
  final video = choice.video.size.totalBytes;
  final audio = choice.audio?.size.totalBytes;
  return video <= 0 || (audio != null && audio <= 0) ? 0 : video + (audio ?? 0);
}

int _choiceBitrate(AndroidVideoChoice choice) =>
    choice.video.bitrate.bitsPerSecond +
    (choice.audio?.bitrate.bitsPerSecond ?? 0);

/// Applies the existing preset selector to Android's downloadable MP4s.
/// Resolution presets cap the result even if a refreshed manifest changes.
AndroidVideoChoice? selectAndroidVideoStream(
  StreamManifest manifest,
  String selector,
) {
  final smallest = selector == smallestVideoSelector;
  final heightLimit = videoHeightLimit(selector);
  final candidates =
      _videoChoices(manifest).where((choice) {
        final resolution = _resolution(choice.video);
        return heightLimit == null ||
            (resolution > 0 && resolution <= heightLimit);
      }).toList()..sort((a, b) {
        if (smallest) {
          final aSize = _choiceSize(a);
          final bSize = _choiceSize(b);
          if (aSize == 0 && bSize > 0) return 1;
          if (bSize == 0 && aSize > 0) return -1;
          return aSize != bSize
              ? aSize.compareTo(bSize)
              : _choiceBitrate(a).compareTo(_choiceBitrate(b));
        }
        final resolution = _resolution(b.video).compareTo(_resolution(a.video));
        if (resolution != 0) return resolution;
        // Prefer AVC for device compatibility when the same resolution exists.
        final avcA = a.video.videoCodec.startsWith('avc');
        final avcB = b.video.videoCodec.startsWith('avc');
        if (avcA != avcB) return avcA ? -1 : 1;
        if ((a.audio == null) != (b.audio == null)) {
          return a.audio == null ? -1 : 1;
        }
        return b.video.bitrate.bitsPerSecond.compareTo(
          a.video.bitrate.bitsPerSecond,
        );
      });
  return candidates.firstOrNull;
}

MuxedStreamInfo? _smallestMuxedStream(Iterable<MuxedStreamInfo> streams) {
  final candidates = streams.toList()
    ..sort((a, b) {
      final aSize = a.size.totalBytes;
      final bSize = b.size.totalBytes;
      if (aSize <= 0 && bSize > 0) return 1;
      if (bSize <= 0 && aSize > 0) return -1;
      final size = aSize.compareTo(bSize);
      return size != 0
          ? size
          : a.bitrate.bitsPerSecond.compareTo(b.bitrate.bitsPerSecond);
    });
  return candidates.firstOrNull;
}

AudioOnlyStreamInfo? _bestAudioStream(
  StreamManifest manifest, {
  bool preferMp4 = false,
}) {
  final streams = _audioStreams(manifest);
  if (!preferMp4) return streams.firstOrNull;
  for (final stream in streams) {
    if (stream.container == StreamContainer.mp4) return stream;
  }
  return streams.firstOrNull;
}

/// Picks the caption tracks requested by `--sub-langs` and sorts the most
/// useful one first (manual before auto-generated, English before others).
List<ClosedCaptionTrackInfo> selectCaptionTracks(
  Iterable<ClosedCaptionTrackInfo> tracks,
  String spec,
) {
  final unique = <String, ClosedCaptionTrackInfo>{};
  for (final track in tracks) {
    unique.putIfAbsent(
      '${track.language.code.toLowerCase()}|${track.isAutoGenerated}',
      () => track,
    );
  }

  final wanted = spec.trim().toLowerCase() == 'all'
      ? unique.values.toList()
      : unique.values
            .where((track) => _matchesCaptionSpec(track.language.code, spec))
            .toList();

  wanted.sort((a, b) {
    final auto = (a.isAutoGenerated ? 1 : 0).compareTo(
      b.isAutoGenerated ? 1 : 0,
    );
    if (auto != 0) return auto;
    final english = (_isEnglish(a.language.code) ? 0 : 1).compareTo(
      _isEnglish(b.language.code) ? 0 : 1,
    );
    if (english != 0) return english;
    return a.language.code.compareTo(b.language.code);
  });
  return wanted;
}

String captionSuffix(ClosedCaptionTrackInfo track) {
  final code = track.language.code.toLowerCase().replaceAll(
    RegExp(r'[^a-z0-9_-]'),
    '_',
  );
  final safe = code.isEmpty ? 'und' : code;
  return track.isAutoGenerated ? '$safe.auto' : safe;
}

bool _matchesCaptionSpec(String code, String spec) {
  final lower = code.toLowerCase();
  for (final raw in spec.split(',')) {
    final token = raw.trim().toLowerCase();
    if (token.isEmpty) continue;
    if (token == lower) return true;
    if (token.endsWith('*')) {
      if (lower.startsWith(token.substring(0, token.length - 1))) return true;
    } else if (lower.startsWith('$token-')) {
      return true;
    }
  }
  return false;
}

bool _isEnglish(String code) {
  final lower = code.toLowerCase();
  return lower == 'en' || lower.startsWith('en-');
}

String _audioExtension(StreamContainer container) =>
    container == StreamContainer.mp4 ? 'm4a' : 'webm';

bool _isAudioJob(DownloadJob job) =>
    job.extraArguments.contains('--extract-audio') ||
    job.formatSelector.trim().startsWith('ba');

/// The audio container requested by the preset (`mp3`, `m4a`, …) or null when
/// the user asked for the original stream.
String? _requestedAudioFormat(DownloadJob job) {
  final index = job.extraArguments.indexOf('--audio-format');
  if (index == -1 || index + 1 >= job.extraArguments.length) return null;
  final value = job.extraArguments[index + 1].toLowerCase();
  return value.isEmpty ? null : value;
}

/// A numeric kbps choice from `--audio-quality`, or null for yt-dlp's VBR
/// syntax (`0`, `best`, …).
int? _requestedAudioBitrate(DownloadJob job) {
  final index = job.extraArguments.lastIndexOf('--audio-quality');
  if (index == -1 || index + 1 >= job.extraArguments.length) return null;
  final text = job.extraArguments[index + 1]
      .toLowerCase()
      .replaceAll('k', '')
      .trim();
  final value = int.tryParse(text);
  if (value == null || value < 64 || value > 512) return null;
  return value;
}

/// The folder part of a yt-dlp output template, without template tokens.
///
/// Playlist templates add a `%(playlist_title|Playlist)s` segment. Since the
/// Android session downloads one item at a time, those token segments are
/// dropped and the file is written to the base folder.
String _baseDirectory(String outputTemplate) {
  var directory = p.dirname(outputTemplate);
  while (p.basename(directory).contains('%(')) {
    final parent = p.dirname(directory);
    if (parent == directory) break;
    directory = parent;
  }
  return directory;
}

String _safeStem(String title) {
  final cleaned = title
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
      .trim();
  return cleaned.isEmpty ? 'MediaBrah tape' : cleaned;
}

/// Stems currently reserved by sessions in this process. A stem covers every
/// extension and its subtitle sidecars, so concurrent downloads with the same
/// title cannot overwrite each other's media or captions.
final Set<String> _reservedStems = <String>{};

String _stemKey(String directory, String stem) =>
    '${p.canonicalize(directory).toLowerCase()}|${stem.toLowerCase()}';

bool _stemsOverlap(String a, String b) =>
    a == b || a.startsWith('$b.') || b.startsWith('$a.');

bool _stemInUse(String directory, String stem) {
  final candidate = stem.toLowerCase();
  final prefix = '${p.canonicalize(directory).toLowerCase()}|';
  for (final key in _reservedStems) {
    if (!key.startsWith(prefix)) continue;
    if (_stemsOverlap(key.substring(prefix.length), candidate)) return true;
  }
  final dir = Directory(directory);
  if (!dir.existsSync()) return false;
  for (final entity in dir.listSync(followLinks: false)) {
    if (entity is! File) continue;
    final name = p.basename(entity.path).toLowerCase();
    final existingStem = p.basenameWithoutExtension(name);
    if (_stemsOverlap(existingStem, candidate)) return true;
    // `title.en.srt` and `title.en.auto.srt` share the media stem `title`.
    if (name.endsWith('.srt') &&
        (existingStem == candidate ||
            existingStem.startsWith('$candidate.') ||
            candidate.startsWith('$existingStem.'))) {
      return true;
    }
  }
  return false;
}

/// Picks a collision-free stem in [directory] and reserves it until released.
String _reserveStem(String directory, String desired) {
  var suffix = 0;
  while (true) {
    final candidate = suffix == 0 ? desired : '$desired ($suffix)';
    if (!_stemInUse(directory, candidate)) {
      _reservedStems.add(_stemKey(directory, candidate));
      return candidate;
    }
    suffix++;
  }
}

void _releaseStem(String directory, String stem) {
  _reservedStems.remove(_stemKey(directory, stem));
}

Future<void> _writeFileAtomically(String path, String contents) async {
  final target = File(path);
  final parent = target.parent;
  await parent.create(recursive: true);
  final stage = await parent.createTemp('.mediabrah-sidecar-');
  try {
    final staged = File(p.join(stage.path, p.basename(path)));
    await staged.writeAsString(contents, flush: true);
    await staged.rename(path);
  } finally {
    try {
      if (await stage.exists()) await stage.delete(recursive: true);
    } catch (_) {}
  }
}

/// A post-download failure (such as a rejected conversion) that should be
/// reported immediately instead of restarting the whole network transfer.
class _ProcessingFailure implements Exception {
  const _ProcessingFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Converts the downloaded audio to the preset's container/bitrate. Returns the
/// path of the verified output. Conversion failures retain the native stream
/// and report an error instead of claiming the requested format succeeded.
Future<String> _finalizeAudio({
  required String filePath,
  required String nativeExtension,
  required String? requestedFormat,
  required int? bitrateKbps,
  required String title,
  String? artist,
}) async {
  final target = requestedFormat?.toLowerCase();
  if (target == null || target.isEmpty) return filePath;
  if (target == nativeExtension && bitrateKbps == null) return filePath;

  final converted = await MobileFfmpeg.convertToFormat(
    filePath,
    format: target,
    bitrateKbps: bitrateKbps,
    title: title,
    artist: artist,
  );
  if (converted == null) {
    throw const _ProcessingFailure(
      'Audio conversion failed. The source was kept; retry this tape.',
    );
  }
  return converted;
}

/// YouTube download session using youtube_explode_dart.
class _AndroidYouTubeSession implements DownloadSession {
  _AndroidYouTubeSession(this.job, this.yt) {
    _controller = StreamController<DownloadProgress>.broadcast();
    _done = _download();
  }

  final DownloadJob job;
  YoutubeExplode yt;
  Directory? _fallbackDirectory;
  int? _extractionSessionId;
  int? _trimSessionId;
  late final ClipRange _clip = clipRangeFrom(job.extraArguments);
  late final String? _subtitleSpec = subtitleLanguageSpec(job.extraArguments);
  late final StreamController<DownloadProgress> _controller;
  late final Future<DownloadResult> _done;

  var _stopped = false;
  var _closed = false;

  @override
  Stream<DownloadProgress> get progress => _controller.stream;

  @override
  Future<DownloadResult> get done => _done;

  @override
  Future<void> stop() async {
    _stopped = true;
    // Closing the client interrupts any in-flight range request.
    yt.close();
    final extraction = _extractionSessionId;
    if (extraction != null) await MobileFfmpeg.cancelExtraction(extraction);
    final trim = _trimSessionId;
    if (trim != null) await MobileFfmpeg.cancelExtraction(trim);
    await _close();
  }

  Future<void> _close() async {
    if (_closed) return;
    _closed = true;
    await _controller.close();
  }

  Future<DownloadResult> _download() async {
    try {
      // Retry once on 403 because YouTube stream URLs expire quickly.
      final attempts = _isAudioJob(job) ? 3 : 2;
      for (var attempt = 1; attempt <= attempts; attempt++) {
        if (_stopped) return const DownloadResult(exitCode: 0, stopped: true);
        try {
          if (attempt > 1) {
            yt.close();
            yt = YoutubeExplode();
            _emit(
              const DownloadProgress(
                stage: DownloadStage.starting,
                message: 'Retrying with another YouTube client…',
              ),
            );
          }
          final result = await _attempt(
            fallback: attempt == 2,
            muxedAudio: attempt == 3,
          );
          if (_stopped) {
            return const DownloadResult(exitCode: 0, stopped: true);
          }
          if (result != null && (result.isSuccess || attempt == attempts)) {
            return result;
          }
          // A null result means the stream URL expired; retry with a fresh
          // manifest. If the retry also fails, surface the friendly 403 text.
          if (attempt == attempts) {
            return DownloadResult(
              exitCode: 403,
              error: _httpError(403, isYouTube: true),
            );
          }
        } catch (error) {
          if (_stopped) {
            return const DownloadResult(exitCode: 0, stopped: true);
          }
          if (error is _ProcessingFailure) {
            return DownloadResult(exitCode: 1, error: error.message);
          }
          if (_isYouTubeRateLimited(error)) {
            return DownloadResult(
              exitCode: 429,
              rateLimited: true,
              error: const YouTubeRateLimitException().message,
            );
          }
          if (attempt == attempts) {
            return DownloadResult(
              exitCode: 1,
              error: _friendlyYouTubeError(error),
            );
          }
        }
      }
      return const DownloadResult(
        exitCode: 1,
        error: 'Download failed after retry',
      );
    } finally {
      yt.close();
      final temporary = _fallbackDirectory;
      try {
        if (temporary != null && await temporary.exists()) {
          await temporary.delete(recursive: true);
        }
      } finally {
        await _close();
      }
    }
  }

  /// Returns a finished result, or null when the caller should retry with a
  /// fresh manifest.
  Future<DownloadResult?> _attempt({
    required bool fallback,
    required bool muxedAudio,
  }) async {
    final videoId = _extractVideoId(job.url);
    if (videoId == null) {
      return const DownloadResult(exitCode: 1, error: 'Invalid YouTube URL');
    }

    final video = await yt.videos
        .get(videoId)
        .timeout(
          const Duration(seconds: 30),
          onTimeout: () {
            yt.close();
            throw TimeoutException('YouTube metadata request timed out.');
          },
        );
    if (_stopped) return const DownloadResult(exitCode: 0, stopped: true);
    _emit(
      const DownloadProgress(
        stage: DownloadStage.starting,
        message: 'Finding an available YouTube stream…',
      ),
    );
    final manifest = await yt.videos.streamsClient
        .getManifest(
          videoId,
          ytClients: [
            fallback ? YoutubeApiClient.tv : YoutubeApiClient.androidSdkless,
          ],
        )
        .timeout(
          const Duration(seconds: 45),
          onTimeout: () {
            yt.close();
            throw TimeoutException('YouTube stream lookup timed out.');
          },
        );

    final isAudio = _isAudioJob(job);
    final requestedFormat = _requestedAudioFormat(job);
    final requestedBitrate = _requestedAudioBitrate(job);
    final videoChoice = isAudio
        ? null
        : selectAndroidVideoStream(manifest, job.formatSelector);
    final StreamInfo? selected = muxedAudio
        ? _smallestMuxedStream(_muxedStreams(manifest))
        : isAudio
        ? _bestAudioStream(manifest, preferMp4: requestedFormat == 'm4a')
        : videoChoice?.video;
    if (selected == null) {
      final heightLimit = videoHeightLimit(job.formatSelector);
      return DownloadResult(
        exitCode: 1,
        error: !isAudio && heightLimit != null
            ? 'No video with sound is available at ${heightLimit}p or lower. '
                  'Inspect the link again and choose another quality.'
            : 'No suitable stream found',
      );
    }

    final separateAudio = videoChoice?.audio;
    if (separateAudio != null) {
      return _downloadAdaptiveVideo(
        videoId,
        video.title,
        selected,
        separateAudio,
      );
    }

    final extension = isAudio && !muxedAudio
        ? _audioExtension(selected.container)
        : 'mp4';
    if (_stopped) return const DownloadResult(exitCode: 0, stopped: true);
    if (muxedAudio) {
      _fallbackDirectory = await Directory.systemTemp.createTemp(
        'mediabrah-audio-',
      );
    }
    final outputDirectory = _baseDirectory(job.outputTemplate);
    String? reservedStem;
    if (!muxedAudio) {
      await Directory(outputDirectory).create(recursive: true);
      reservedStem = _reserveStem(outputDirectory, _safeStem(video.title));
    }
    final filePath = muxedAudio
        ? p.join(_fallbackDirectory!.path, 'source.mp4')
        : p.join(outputDirectory, '$reservedStem.$extension');
    await Directory(p.dirname(filePath)).create(recursive: true);

    try {
      _emit(
        DownloadProgress(
          stage: DownloadStage.starting,
          message: muxedAudio
              ? 'Audio fallback: downloading video (uses more data)…'
              : 'Connecting to the media server…',
          filePath: filePath,
        ),
      );

      final totalBytes = selected.size.totalBytes;
      final downloadedBytes = await _downloadStream(
        selected,
        filePath,
        totalBytes: totalBytes,
        progressPath: filePath,
        message: muxedAudio ? 'Audio fallback · extra data' : null,
      );
      if (_stopped) return const DownloadResult(exitCode: 0, stopped: true);

      var finalPath = filePath;
      if (isAudio) {
        _emit(
          DownloadProgress(
            stage: DownloadStage.processing,
            message: muxedAudio
                ? 'Extracting audio from fallback video…'
                : null,
            fraction: 1,
            downloadedBytes: downloadedBytes,
            totalBytes: totalBytes > 0 ? totalBytes : downloadedBytes,
            filePath: filePath,
          ),
        );
        if (muxedAudio) {
          final extracted = await MobileFfmpeg.extractAudio(
            filePath,
            format: requestedFormat,
            bitrateKbps: requestedBitrate,
            title: video.title,
            artist: video.author,
            isStopped: () => _stopped,
            onSession: (id) => _extractionSessionId = id,
          );
          if (_stopped) return const DownloadResult(exitCode: 0, stopped: true);
          final published = await _publishDownload(extracted, video.title);
          if (published == null) {
            return const DownloadResult(exitCode: 0, stopped: true);
          }
          finalPath = published;
        } else {
          finalPath = await _finalizeAudio(
            filePath: filePath,
            nativeExtension: extension,
            requestedFormat: requestedFormat,
            bitrateKbps: requestedBitrate,
            title: video.title,
            artist: video.author,
          );
        }
      }

      final trimmed = await _applyClip(finalPath);
      if (_stopped) {
        // Pausing during a cut must not discard the downloaded output.
        return const DownloadResult(exitCode: 0, stopped: true);
      }
      if (trimmed == null) {
        try {
          await File(finalPath).delete();
        } catch (_) {}
        return const DownloadResult(
          exitCode: 1,
          error: 'Trimming failed. The tape was not saved.',
        );
      }
      return await _finish(videoId, trimmed);
    } finally {
      if (reservedStem != null) {
        _releaseStem(outputDirectory, reservedStem);
      }
    }
  }

  Future<DownloadResult> _downloadAdaptiveVideo(
    String videoId,
    String title,
    StreamInfo video,
    StreamInfo audio,
  ) async {
    final temp = await Directory.systemTemp.createTemp('mediabrah-video-');
    try {
      final videoPath = p.join(temp.path, 'video.mp4');
      final audioPath = p.join(temp.path, 'audio.m4a');
      final output = p.join(temp.path, 'combined.mp4');
      final videoSize = video.size.totalBytes;
      final audioSize = audio.size.totalBytes;
      final total = videoSize > 0 && audioSize > 0 ? videoSize + audioSize : 0;
      final received = await _downloadStream(
        video,
        videoPath,
        totalBytes: total,
        message: 'Downloading video…',
      );
      if (_stopped) return const DownloadResult(exitCode: 0, stopped: true);
      await _downloadStream(
        audio,
        audioPath,
        totalBytes: total,
        offset: received,
        message: 'Downloading sound…',
      );
      if (_stopped) return const DownloadResult(exitCode: 0, stopped: true);
      _emit(
        const DownloadProgress(
          stage: DownloadStage.processing,
          fraction: 1,
          message: 'Combining video and sound…',
        ),
      );
      await MobileFfmpeg.mergeVideo(
        videoPath,
        audioPath,
        output,
        isStopped: () => _stopped,
        onSession: (id) => _extractionSessionId = id,
      );
      if (_stopped) return const DownloadResult(exitCode: 0, stopped: true);
      await File(videoPath).delete();
      await File(audioPath).delete();
      final trimmed = await _applyClip(output);
      if (_stopped) {
        // Keep the completed media when paused during the cut instead of
        // dropping the temporary output in cleanup.
        try {
          await _publishDownload(output, title, evenIfStopped: true);
        } catch (_) {}
        return const DownloadResult(exitCode: 0, stopped: true);
      }
      if (trimmed == null) {
        return const DownloadResult(
          exitCode: 1,
          error: 'Trimming failed. The tape was not saved.',
        );
      }
      final path = await _publishDownload(trimmed, title);
      if (path == null) return const DownloadResult(exitCode: 0, stopped: true);
      return await _finish(videoId, path);
    } finally {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<String?> _publishDownload(
    String source,
    String title, {
    bool evenIfStopped = false,
  }) async {
    if (_stopped && !evenIfStopped) return null;
    final directory = _baseDirectory(job.outputTemplate);
    final destination = await Directory(directory).create(recursive: true);
    final extension = p.extension(source).replaceFirst('.', '').toLowerCase();
    final stem = _reserveStem(directory, _safeStem(title));
    final target = p.join(directory, '$stem.$extension');
    final temp = await destination.createTemp('.mediabrah-publish-');
    try {
      final staging = await File(source).copy(p.join(temp.path, 'media.part'));
      if (_stopped && !evenIfStopped) return null;
      await staging.rename(target);
      return target;
    } finally {
      _releaseStem(directory, stem);
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<int> _downloadStream(
    StreamInfo stream,
    String path, {
    required int totalBytes,
    int offset = 0,
    String? progressPath,
    String? message,
  }) async {
    final file = File(path);
    final sink = file.openWrite();
    var received = 0;
    var complete = false;
    try {
      // The stream client supplies the required headers and range requests.
      final data = yt.videos.streamsClient
          .get(stream)
          .timeout(
            const Duration(seconds: 30),
            onTimeout: (sink) {
              yt.close();
              sink.addError(
                TimeoutException('YouTube stopped sending audio/video data.'),
              );
              sink.close();
            },
          );
      await sink.addStream(
        data.takeWhile((_) => !_stopped).map((chunk) {
          received += chunk.length;
          final bytes = offset + received;
          _emit(
            DownloadProgress(
              stage: DownloadStage.downloading,
              message: message,
              fraction: totalBytes > 0
                  ? (bytes / totalBytes).clamp(0, 1)
                  : null,
              downloadedBytes: bytes,
              totalBytes: totalBytes > 0 ? totalBytes : null,
              filePath: progressPath,
            ),
          );
          return chunk;
        }),
      );
      await sink.flush();
      if (!_stopped && (received == 0 || received < stream.size.totalBytes)) {
        throw const HttpException(
          'YouTube ended the stream before the download finished.',
        );
      }
      complete = !_stopped;
      return received;
    } finally {
      try {
        await sink.close();
      } finally {
        if (!complete && await file.exists()) await file.delete();
      }
    }
  }

  Future<DownloadResult> _finish(String videoId, String finalPath) async {
    if (_stopped) {
      return const DownloadResult(exitCode: 0, stopped: true);
    }

    String? warning;
    var rateLimited = false;
    try {
      warning = await _writeSubtitles(videoId, finalPath);
    } on YouTubeRateLimitException {
      rateLimited = true;
      warning = 'Saved media. YouTube limited the subtitle requests.';
    }

    if (_stopped) {
      return const DownloadResult(exitCode: 0, stopped: true);
    }

    final finalSize = await File(finalPath).length();
    _emit(
      DownloadProgress(
        stage: DownloadStage.completed,
        fraction: 1,
        downloadedBytes: finalSize,
        totalBytes: finalSize,
        filePath: finalPath,
      ),
    );

    return DownloadResult(
      exitCode: 0,
      filePath: finalPath,
      warning: warning,
      rateLimited: rateLimited,
    );
  }

  Future<String?> _applyClip(String path) async {
    if (_clip.isEmpty) return path;
    _emit(
      DownloadProgress(
        stage: DownloadStage.processing,
        message: 'Trimming the tape…',
        filePath: path,
      ),
    );
    final result = await MobileFfmpeg.trimClip(
      path,
      start: _clip.start,
      end: _clip.end,
      isStopped: () => _stopped,
      onSession: (id) => _trimSessionId = id,
    );
    return result;
  }

  Future<String?> _writeSubtitles(String videoId, String mediaPath) async {
    final spec = _subtitleSpec;
    if (spec == null || _stopped) return null;
    try {
      _emit(
        DownloadProgress(
          stage: DownloadStage.processing,
          message: 'Saving subtitles…',
          filePath: mediaPath,
        ),
      );
      final manifest = await yt.videos.closedCaptions
          .getManifest(videoId)
          .timeout(const Duration(seconds: 30));
      final tracks = selectCaptionTracks(manifest.tracks, spec);
      if (tracks.isEmpty) {
        return 'Saved media. No source subtitles matched the requested languages.';
      }

      final base = p.withoutExtension(mediaPath);
      var saved = false;
      for (final track in tracks) {
        if (_stopped) return null;
        final ClosedCaptionTrack captions;
        try {
          captions = await yt.videos.closedCaptions
              .get(track)
              .timeout(const Duration(seconds: 30));
        } catch (error) {
          if (_isYouTubeRateLimited(error)) rethrow;
          // An individual caption track can fail while another still works.
          continue;
        }
        if (_stopped) return null;
        final cues = [
          for (final caption in captions.captions)
            SubtitleCue(
              start: caption.offset,
              end: caption.offset + caption.duration,
              text: caption.text,
            ),
        ];
        final sliced = SubtitleWriter.shiftAndClip(
          cues,
          start: _clip.start,
          end: _clip.end,
        );
        if (sliced.isEmpty) continue;

        final path = '$base.${captionSuffix(track)}.srt';
        final content = SubtitleWriter.toSrt(sliced);
        await _writeFileAtomically(path, content);
        if (!saved) {
          await _writeFileAtomically('$base.srt', content);
          saved = true;
        }
      }
      return saved
          ? null
          : 'Saved media. No usable source subtitles were available.';
    } catch (error) {
      if (_isYouTubeRateLimited(error)) {
        throw const YouTubeRateLimitException();
      }
      // Subtitles are an optional extra; keep the downloaded media.
      return 'Saved media, but the source subtitles could not be saved.';
    }
  }

  void _emit(DownloadProgress progress) {
    if (_closed) return;
    _controller.add(progress);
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
  late final ClipRange _clip = clipRangeFrom(job.extraArguments);

  HttpClient? _client;
  int? _trimSessionId;
  var _stopped = false;
  var _closed = false;

  @override
  Stream<DownloadProgress> get progress => _controller.stream;

  @override
  Future<DownloadResult> get done => _done;

  @override
  Future<void> stop() async {
    _stopped = true;
    _client?.close(force: true);
    _client = null;
    final trim = _trimSessionId;
    if (trim != null) await MobileFfmpeg.cancelExtraction(trim);
    await _close();
  }

  Future<void> _close() async {
    if (_closed) return;
    _closed = true;
    await _controller.close();
  }

  Future<DownloadResult> _download() async {
    try {
      // Retry once: some hosts hand out a fresh URL on a second request.
      for (var attempt = 1; attempt <= 2; attempt++) {
        if (_stopped) return const DownloadResult(exitCode: 0, stopped: true);
        try {
          final result = await _attempt();
          if (_stopped) {
            return const DownloadResult(exitCode: 0, stopped: true);
          }
          if (result != null) return result;
          if (attempt == 2) {
            return DownloadResult(
              exitCode: 403,
              error: _httpError(403, isYouTube: false),
            );
          }
        } catch (error) {
          if (_stopped) {
            return const DownloadResult(exitCode: 0, stopped: true);
          }
          if (error is _ProcessingFailure) {
            return DownloadResult(exitCode: 1, error: error.message);
          }
          if (attempt == 2) {
            return DownloadResult(exitCode: 1, error: error.toString());
          }
        }
      }
      return const DownloadResult(
        exitCode: 1,
        error: 'Download failed after retry',
      );
    } finally {
      await _close();
    }
  }

  Future<DownloadResult?> _attempt() async {
    // Uri.pathSegments is already percent-decoded; decoding again corrupts
    // names such as `a%2520b.mp4` and throws on literal percent signs.
    final segments = job.url.pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList();
    final rawName = segments.isEmpty ? '' : segments.last;
    final extension = p.extension(rawName).replaceFirst('.', '').toLowerCase();
    final fileName = p.basename(rawName).trim().isEmpty
        ? 'MediaBrah download'
        : p.basename(rawName);
    final outputDirectory = _baseDirectory(job.outputTemplate);

    _client = HttpClient();
    final request = await _client!.getUrl(job.url);
    request.followRedirects = true;
    request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
    final response = await request.close();

    if (response.statusCode == 403 || response.statusCode == 410) {
      await response.listen(null, onError: (_) {}).cancel();
      _client?.close(force: true);
      _client = null;
      return null;
    }
    if (response.statusCode != 200) {
      await response.listen(null, onError: (_) {}).cancel();
      return DownloadResult(
        exitCode: response.statusCode,
        error: _httpError(response.statusCode, isYouTube: false),
      );
    }

    await Directory(outputDirectory).create(recursive: true);
    final stem = _reserveStem(
      outputDirectory,
      p.basenameWithoutExtension(fileName),
    );
    final suffix = p.extension(fileName);
    final filePath = p.join(
      outputDirectory,
      extension.isEmpty ? stem : '$stem$suffix',
    );
    try {
      final totalBytes = response.contentLength > 0
          ? response.contentLength
          : null;
      final file = File(filePath);
      final sink = file.openWrite();
      var downloadedBytes = 0;

      try {
        await for (final chunk in response) {
          if (_stopped) break;
          downloadedBytes += chunk.length;
          sink.add(chunk);
          if (totalBytes != null) {
            _emit(
              DownloadProgress(
                stage: DownloadStage.downloading,
                fraction: (downloadedBytes / totalBytes).clamp(0, 1),
                downloadedBytes: downloadedBytes,
                totalBytes: totalBytes,
                filePath: filePath,
              ),
            );
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
        _client?.close(force: true);
        _client = null;
      }

      if (_stopped) {
        try {
          await file.delete();
        } catch (_) {}
        return const DownloadResult(exitCode: 0, stopped: true);
      }

      var finalPath = filePath;
      final requested = _requestedAudioFormat(job);
      if (_isAudioJob(job) && requested != null) {
        final sourceExtension = extension.isEmpty ? 'mp4' : extension;
        _emit(
          DownloadProgress(
            stage: DownloadStage.processing,
            fraction: 1,
            downloadedBytes: downloadedBytes,
            totalBytes: totalBytes ?? downloadedBytes,
            filePath: filePath,
          ),
        );
        finalPath = await _finalizeAudio(
          filePath: filePath,
          nativeExtension: sourceExtension,
          requestedFormat: requested,
          bitrateKbps: _requestedAudioBitrate(job),
          title: p.basenameWithoutExtension(fileName),
        );
      }

      if (!_clip.isEmpty) {
        _emit(
          DownloadProgress(
            stage: DownloadStage.processing,
            message: 'Trimming the tape…',
            filePath: finalPath,
          ),
        );
        final trimmed = await MobileFfmpeg.trimClip(
          finalPath,
          start: _clip.start,
          end: _clip.end,
          isStopped: () => _stopped,
          onSession: (id) => _trimSessionId = id,
        );
        if (_stopped) {
          // Leave the completed download in place when the user pauses/stop
          // during the cut instead of deleting it as a trim failure.
          return const DownloadResult(exitCode: 0, stopped: true);
        }
        if (trimmed == null) {
          try {
            await File(finalPath).delete();
          } catch (_) {}
          return const DownloadResult(
            exitCode: 1,
            error: 'Trimming failed. The tape was not saved.',
          );
        }
        finalPath = trimmed;
      }

      if (_stopped) {
        return const DownloadResult(exitCode: 0, stopped: true);
      }

      final finalSize = await File(finalPath).length();
      _emit(
        DownloadProgress(
          stage: DownloadStage.completed,
          fraction: 1,
          downloadedBytes: finalSize,
          totalBytes: finalSize,
          filePath: finalPath,
        ),
      );

      return DownloadResult(exitCode: 0, filePath: finalPath);
    } finally {
      _releaseStem(outputDirectory, stem);
    }
  }

  void _emit(DownloadProgress progress) {
    if (_closed) return;
    _controller.add(progress);
  }
}

const _userAgent =
    'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';

String _friendlyYouTubeError(Object error) {
  if (_isMissingYouTubeStreamUrl(error)) return _missingYouTubeStreamMessage;
  if (error is TimeoutException) {
    return 'YouTube did not respond after two attempts. Please retry on another '
        'network or try again later.';
  }
  if (error is FatalFailureException && error.statusCode == 403) {
    return _httpError(403, isYouTube: true);
  }
  if (error is VideoRequiresPurchaseException) {
    return 'This video is not free to download (purchase or membership '
        'required).';
  }
  if (error is VideoUnavailableException) {
    return 'This video is unavailable. It may be private, deleted, or '
        'blocked in your region.';
  }
  if (error is VideoUnplayableException) {
    return 'YouTube will not play this video. It may be age-restricted or '
        'require sign-in.';
  }
  final text = error.toString();
  if (text.contains('403')) {
    return _httpError(403, isYouTube: true);
  }
  return text;
}

const _missingYouTubeStreamMessage =
    'No downloadable streams for this video on Android. Try again later or '
    'try the Windows version.';

bool _isMissingYouTubeStreamUrl(Object error) =>
    error is ArgumentError &&
    '${error.message}'.startsWith('No host specified in URI');

bool _isYouTubeRateLimited(Object error) =>
    error is RequestLimitExceededException ||
    error is YouTubeRateLimitException ||
    YouTubeRateLimitException.matches(error.toString());

String _httpError(int statusCode, {required bool isYouTube}) {
  if (statusCode == 403) {
    if (isYouTube) {
      return 'Download failed: HTTP 403\n\n'
          'This usually means:\n'
          '• Video is age-restricted, private, or members-only\n'
          '• Geo-blocked in your region\n'
          '• Copyright/DRM protection\n\n'
          'Try the Windows version (uses yt-dlp with cookies) for better success.';
    }
    return 'Download failed: HTTP 403\n\n'
        'Server returned 403 Forbidden.\n'
        '• File may require authentication/cookies\n'
        '• Link may be expired or region-locked\n'
        '• Try opening the URL in a browser first';
  }
  return 'Download failed: HTTP $statusCode';
}
