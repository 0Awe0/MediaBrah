import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/android_download_engine.dart';
import 'package:mediabrah/core/engine/download_engine.dart';
import 'package:mediabrah/core/engine/download_extras.dart';
import 'package:mediabrah/core/engine/download_job.dart';
import 'package:mediabrah/core/engine/download_paths.dart';
import 'package:mediabrah/core/engine/media_metadata.dart';
import 'package:mediabrah/core/links/media_link.dart';
import 'package:path/path.dart' as p;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class _BundledEngine extends UnavailableEngine {
  _BundledEngine() : super('not implemented');

  @override
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false}) async =>
      MediaMetadata(
        id: 'test',
        title: playlist ? 'Playlist' : 'Video',
        webpageUrl: url,
      );

  DownloadJob? requestedJob;

  @override
  Future<DownloadSession> startDownload(DownloadJob job) async {
    requestedJob = job;
    return _Session();
  }
}

class _Session extends Fake implements DownloadSession {}

class _YouTube extends Fake implements YoutubeExplode {
  _YouTube(StreamClient streams) : videos = _Videos(streams);

  @override
  final VideoClient videos;
}

class _Videos extends Fake implements VideoClient {
  _Videos(this.streamsClient);

  @override
  final StreamClient streamsClient;

  @override
  Future<Video> get(dynamic videoId) async => Video(
    VideoId.fromString(videoId),
    'Test video',
    'Test channel',
    ChannelId('UCabcdefghijklmnopqrstuv'),
    null,
    null,
    null,
    '',
    const Duration(seconds: 20),
    const ThumbnailSet('abcdefghijk'),
    null,
    const Engagement(0, null, null),
    false,
  );
}

class _Streams extends Fake implements StreamClient {
  _Streams(this.fallback);

  final FutureOr<StreamManifest> Function() fallback;

  @override
  Future<StreamManifest> getManifest(
    dynamic videoId, {
    bool fullManifest = false,
    List<YoutubeApiClient>? ytClients,
    bool requireWatchPage = true,
  }) async {
    if (ytClients?.single == YoutubeApiClient.androidSdkless) {
      throw TimeoutException('First client did not respond');
    }
    return fallback();
  }
}

MuxedStreamInfo _stream({
  required int width,
  required int height,
  required int bytes,
  required int bitrate,
  String container = 'mp4',
}) => MuxedStreamInfo.fromJson({
  'videoId': {'value': 'abcdefghijk'},
  'tag': 18,
  'url': 'https://example.com/stream',
  'container': {'name': container},
  'size': {'totalBytes': bytes},
  'bitrate': {'bitsPerSecond': bitrate},
  'audioCodec': 'aac',
  'videoCodec': 'avc1',
  'qualityLabel': '${height}p',
  'videoQuality': 'unknown',
  'videoResolution': {'width': width, 'height': height},
  'framerate': {'framesPerSecond': 30},
  'codec': 'video/$container',
});

void main() {
  final youtubeUrl = Uri.parse('https://www.youtube.com/watch?v=abcdefghijk');

  test(
    'Android uses the bundled engine for YouTube inspection and recording',
    () async {
      final bundled = _BundledEngine();
      final engine = AndroidDownloadEngine(prepareYtDlp: () async => bundled);
      final directory = await Directory.systemTemp.createTemp('yt-dlp-route-');
      addTearDown(() => directory.delete(recursive: true));
      final metadata = await engine.fetchMetadata(youtubeUrl, playlist: true);
      expect(metadata.title, 'Playlist');

      final session = await engine.startDownload(
        DownloadJob(
          url: youtubeUrl,
          formatSelector: 'bv*+ba/b',
          taskId: 'download-1',
          outputTemplate: DownloadPaths.outputTemplate(directory.path),
          extraArguments: ['--write-subs'],
        ),
      );
      final job = bundled.requestedJob!;
      expect(session, isA<_Session>());
      expect(p.basename(job.outputTemplate), '%(title)s [download-1].%(ext)s');
      expect(job.formatSelector, 'bv*+ba/b');
      expect(
        job.extraArguments,
        containsAll([
          '--no-overwrites',
          '--format-sort',
          'res,vcodec:h264,vcodec:vp9,hdr:0,fps,acodec:aac',
          '--remux-video',
          'mp4',
          '--write-subs',
        ]),
      );
    },
  );

  test(
    'shared social posts, embedded pages and manifests reach yt-dlp intact',
    () async {
      final bundled = _BundledEngine();
      final engine = AndroidDownloadEngine(prepareYtDlp: () async => bundled);
      final directory = await Directory.systemTemp.createTemp('web-route-');
      addTearDown(() => directory.delete(recursive: true));
      for (final url in [
        'https://x.com/user/status/123?s=20',
        'https://twitter.com/user/status/123/video/1',
        'https://www.facebook.com/watch/?v=456',
        'https://www.facebook.com/reel/456/',
        'https://fb.watch/abc/',
        'https://example.org/article',
        'https://example.org/live.m3u8?token=abc',
      ]) {
        final link = MediaLinkParser.parse('Shared post: $url');
        expect(
          (await engine.fetchMetadata(link.uri)).webpageUrl.toString(),
          url,
        );
        await engine.startDownload(
          DownloadJob(
            url: link.uri,
            formatSelector: 'bv*+ba/b',
            outputTemplate: DownloadPaths.outputTemplate(directory.path),
          ),
        );
        expect(bundled.requestedJob!.url.toString(), url);
        expect(bundled.requestedJob!.extraArguments, contains('--remux-video'));
      }
      await expectLater(
        engine.fetchMetadata(Uri.parse('file:///video.mp4')),
        throwsA(isA<EngineException>()),
      );
    },
  );

  test('hostless stream URLs do not discard YouTube video details', () async {
    final engine = AndroidDownloadEngine(
      youtube: _YouTube(
        _Streams(() => throw ArgumentError('No host specified in URI ')),
      ),
    );
    final metadata = await engine.fetchMetadata(youtubeUrl);
    expect(metadata.title, 'Test video');
    expect(metadata.duration, const Duration(seconds: 20));
    expect(metadata.formats, isEmpty);
    expect(
      metadata.downloadUnavailableReason,
      contains('No downloadable streams'),
    );
  });

  test('a valid fallback still reports downloadable video formats', () async {
    final stream = _stream(width: 426, height: 240, bytes: 100, bitrate: 700);
    final engine = AndroidDownloadEngine(
      youtube: _YouTube(_Streams(() => StreamManifest([stream]))),
    );
    final metadata = await engine.fetchMetadata(youtubeUrl);
    expect(metadata.downloadUnavailableReason, isNull);
    expect(metadata.videoFormats.single.height, 240);
  });

  test('Android video selection ranks MP4s and never exceeds a cap', () {
    final small = _stream(width: 426, height: 240, bytes: 100, bitrate: 700);
    final large = _stream(width: 640, height: 360, bytes: 200, bitrate: 500);
    final portrait = _stream(width: 360, height: 640, bytes: 300, bitrate: 800);
    final webm = _stream(
      width: 1280,
      height: 720,
      bytes: 10,
      bitrate: 100,
      container: 'webm',
    );
    final manifest = StreamManifest([small, large, portrait, webm]);

    expect(
      selectAndroidVideoStream(manifest, 'bv*+ba/b')?.video,
      same(portrait),
    );
    expect(
      selectAndroidVideoStream(manifest, smallestVideoSelector)?.video,
      same(small),
    );
    expect(
      selectAndroidVideoStream(manifest, 'b[height<=360]/b')?.video,
      same(portrait),
    );
    expect(
      selectAndroidVideoStream(manifest, 'b[height<=240]/b')?.video,
      same(small),
    );
    expect(selectAndroidVideoStream(manifest, 'b[height<=144]/b'), isNull);
    expect(selectAndroidVideoStream(StreamManifest([webm]), 'b'), isNull);
  });

  test('HD and 4K are eligible only when Android can also save sound', () {
    VideoOnlyStreamInfo videoOnly(int height, int width) =>
        VideoOnlyStreamInfo.fromJson({
          'videoId': {'value': 'abcdefghijk'},
          'tag': height,
          'url': 'https://example.com/video',
          'container': {'name': 'mp4'},
          'size': {'totalBytes': height},
          'bitrate': {'bitsPerSecond': 2000},
          'videoCodec': 'avc1',
          'qualityLabel': '${height}p',
          'videoQuality': 'unknown',
          'videoResolution': {'width': width, 'height': height},
          'framerate': {'framesPerSecond': 30},
          'codec': 'video/mp4',
          'fragments': [],
        });
    final hd = videoOnly(1080, 1920);
    final uhd = videoOnly(2160, 3840);
    final muxed = _stream(width: 640, height: 360, bytes: 1150, bitrate: 1000);
    final aac = AudioOnlyStreamInfo.fromJson({
      'videoId': {'value': 'abcdefghijk'},
      'tag': 140,
      'url': 'https://example.com/audio',
      'container': {'name': 'mp4'},
      'size': {'totalBytes': 200},
      'bitrate': {'bitsPerSecond': 128},
      'audioCodec': 'mp4a.40.2',
      'qualityLabel': 'medium',
      'codec': 'audio/mp4',
      'fragments': [],
    });
    final manifest = StreamManifest([muxed, hd, uhd, aac]);
    expect(selectAndroidVideoStream(manifest, 'bv*+ba/b'), (
      video: uhd,
      audio: aac,
    ));
    expect(selectAndroidVideoStream(manifest, 'b[height<=1080]'), (
      video: hd,
      audio: aac,
    ));
    expect(
      selectAndroidVideoStream(manifest, smallestVideoSelector)?.video,
      same(muxed),
    );
    expect(
      selectAndroidVideoStream(StreamManifest([muxed, hd]), 'b')?.video,
      same(muxed),
    );
    expect(selectAndroidVideoStream(StreamManifest([hd, uhd]), 'b'), isNull);
  });

  test(
    'inspecting a direct URL reads headers without downloading the body',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final hold = Completer<void>();
      server.listen((request) async {
        request.response.headers.contentType = ContentType('audio', 'mpeg');
        request.response.add(List<int>.filled(1024 * 64, 1));
        await request.response.flush();
        await hold.future;
        await request.response.close();
      });
      addTearDown(() async {
        if (!hold.isCompleted) hold.complete();
        await server.close(force: true);
      });

      final engine = AndroidDownloadEngine(
        prepareYtDlp: () => fail('Direct files should skip yt-dlp'),
      );
      final metadata = await engine
          .fetchMetadata(
            Uri.parse('http://127.0.0.1:${server.port}/100%25%20tape.mp3'),
          )
          .timeout(const Duration(seconds: 2));

      expect(metadata.title, '100% tape.mp3');
      expect(metadata.formats.single.ext, 'mp3');
    },
  );

  test('direct downloads keep percent-decoded filenames intact', () async {
    final temp = await Directory.systemTemp.createTemp('mediabrah-direct-');
    addTearDown(() => temp.delete(recursive: true));
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response.add(List<int>.filled(2048, 7));
      await request.response.close();
    });

    final engine = AndroidDownloadEngine(
      prepareYtDlp: () => fail('Direct files should skip yt-dlp'),
    );
    final session = await engine.startDownload(
      DownloadJob(
        url: Uri.parse('http://127.0.0.1:${server.port}/100%25%20tape.mp3'),
        formatSelector: 'b',
        outputTemplate: DownloadPaths.outputTemplate(temp.path),
      ),
    );
    final result = await session.done;

    expect(result.isSuccess, isTrue, reason: result.error);
    expect(p.basename(result.filePath!), '100% tape.mp3');
    expect(await File(result.filePath!).length(), 2048);
  });

  test(
    'direct downloads avoid overwriting media, sidecars and siblings',
    () async {
      final temp = await Directory.systemTemp.createTemp('mediabrah-collide-');
      addTearDown(() => temp.delete(recursive: true));
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var requests = 0;
      server.listen((request) async {
        requests++;
        request.response.add(List<int>.filled(1024 + requests, requests));
        await request.response.close();
      });

      final original = File(p.join(temp.path, 'tape.mp3'));
      final sidecar = File(p.join(temp.path, 'tape.srt'));
      await original.writeAsString('original audio');
      await sidecar.writeAsString('original captions');
      final job = DownloadJob(
        url: Uri.parse('http://127.0.0.1:${server.port}/tape.mp3'),
        formatSelector: 'b',
        outputTemplate: DownloadPaths.outputTemplate(temp.path),
      );
      final first = await (await AndroidDownloadEngine().startDownload(job))
          .done;
      final second = await (await AndroidDownloadEngine().startDownload(job))
          .done;

      expect(first.isSuccess, isTrue, reason: first.error);
      expect(second.isSuccess, isTrue, reason: second.error);
      expect(
        {p.basename(first.filePath!), p.basename(second.filePath!)},
        {'tape (1).mp3', 'tape (2).mp3'},
      );
      expect(await original.readAsString(), 'original audio');
      expect(await sidecar.readAsString(), 'original captions');
    },
  );

  test(
    'conversion failure stops without retrying or deleting source',
    () async {
      final temp = await Directory.systemTemp.createTemp('mediabrah-convert-');
      addTearDown(() => temp.delete(recursive: true));
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var requests = 0;
      server.listen((request) async {
        requests++;
        request.response.add(List<int>.filled(2048, 4));
        await request.response.close();
      });

      final session = await AndroidDownloadEngine().startDownload(
        DownloadJob(
          url: Uri.parse('http://127.0.0.1:${server.port}/song.m4a'),
          formatSelector: 'ba',
          outputTemplate: DownloadPaths.outputTemplate(temp.path),
          extraArguments: const [
            '--extract-audio',
            '--audio-format',
            'mp3',
            '--audio-quality',
            '192K',
          ],
        ),
      );
      final result = await session.done;

      expect(result.isSuccess, isFalse);
      expect(result.error, contains('Audio conversion failed'));
      expect(requests, 1);
      final files = temp.listSync().whereType<File>().toList();
      expect(files.map((file) => p.basename(file.path)), ['song.m4a']);
      expect(await files.single.length(), 2048);
    },
  );

  test(
    'unwritable destinations fail before a transfer session starts',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'mediabrah-destination-',
      );
      addTearDown(() => root.delete(recursive: true));
      final path = p.join(root.path, 'unavailable');
      await File(path).create();

      await expectLater(
        AndroidDownloadEngine().startDownload(
          DownloadJob(
            url: Uri.parse('https://example.com/tape.mp3'),
            formatSelector: 'ba',
            outputTemplate: DownloadPaths.outputTemplate(path, playlist: true),
            playlist: true,
          ),
        ),
        throwsA(
          isA<EngineException>().having(
            (error) => error.message,
            'message',
            contains('download folder is unavailable'),
          ),
        ),
      );
    },
  );
}
