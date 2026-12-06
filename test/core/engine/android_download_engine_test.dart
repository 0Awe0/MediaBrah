import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/android_download_engine.dart';
import 'package:mediabrah/core/engine/download_engine.dart';
import 'package:mediabrah/core/engine/download_extras.dart';
import 'package:mediabrah/core/engine/download_job.dart';
import 'package:mediabrah/core/engine/download_paths.dart';
import 'package:path/path.dart' as p;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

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

    expect(selectAndroidVideoStream(manifest, 'bv*+ba/b'), same(portrait));
    expect(
      selectAndroidVideoStream(manifest, smallestVideoSelector),
      same(small),
    );
    expect(
      selectAndroidVideoStream(manifest, 'b[height<=360]/b'),
      same(portrait),
    );
    expect(selectAndroidVideoStream(manifest, 'b[height<=240]/b'), same(small));
    expect(selectAndroidVideoStream(manifest, 'b[height<=144]/b'), isNull);
    expect(selectAndroidVideoStream(StreamManifest([webm]), 'b'), isNull);
  });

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
