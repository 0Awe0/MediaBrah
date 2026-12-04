import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/mobile_ffmpeg.dart';

void main() {
  List<String> arguments(String? format, String codec) =>
      MobileFfmpeg.extractionArguments(
        'source video.mp4',
        'output audio',
        format: format,
        sourceCodec: codec,
        title: 'A song',
        artist: 'An artist',
      );

  test('MP3 explicitly encodes only the first audio stream', () {
    final args = arguments('mp3', 'aac');
    expect(args[args.indexOf('-c:a') + 1], 'libmp3lame');
    expect(args[args.indexOf('-map') + 1], '0:a:0');
    expect(args, containsAll(['-vn', '-sn', '-dn', '320k']));
    expect(args, contains('source video.mp4'));
    expect(args, containsAll(['title=A song', 'artist=An artist']));
  });

  test('M4A copies compatible AAC and encodes incompatible Opus', () {
    final aac = arguments('m4a', 'aac');
    final opus = arguments('m4a', 'opus');
    expect(aac[aac.indexOf('-c:a') + 1], 'copy');
    expect(aac, isNot(contains('-b:a')));
    expect(opus[opus.indexOf('-c:a') + 1], 'aac');
  });

  test('Original never re-encodes source audio', () {
    for (final codec in ['aac', 'opus', 'mp3']) {
      final args = arguments(null, codec);
      expect(args[args.indexOf('-c:a') + 1], 'copy');
      expect(args, isNot(contains('-b:a')));
      expect(args, contains('-vn'));
    }
  });

  test('explicit M4A bitrate re-encodes even compatible AAC', () {
    final args = MobileFfmpeg.extractionArguments(
      'source.mp4',
      'output.m4a',
      format: 'm4a',
      bitrateKbps: 128,
      sourceCodec: 'aac',
      title: 'A song',
      artist: 'An artist',
    );
    expect(args[args.indexOf('-c:a') + 1], 'aac');
    expect(args[args.indexOf('-b:a') + 1], '128k');
  });
}
