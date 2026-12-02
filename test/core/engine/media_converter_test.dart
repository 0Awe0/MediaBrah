import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/media_converter.dart';

void main() {
  test('audio targets strip video and pick codecs', () {
    final args = MediaConverter.buildArgs(
      inputPath: 'in.mp4',
      outputPath: 'out.mp3',
      format: ConversionFormat.mp3,
    );

    expect(args.first, '-y');
    expect(args, containsAllInOrder(['-i', 'in.mp4']));
    expect(args, contains('-vn'));
    expect(args, contains('libmp3lame'));
    expect(args.last, 'out.mp3');
  });

  test('video targets keep a video codec', () {
    final args = MediaConverter.buildArgs(
      inputPath: 'in.mkv',
      outputPath: 'out.webm',
      format: ConversionFormat.webm,
    );

    expect(args, contains('libvpx-vp9'));
    expect(args, isNot(contains('-vn')));
    expect(args.last, 'out.webm');
  });

  test('formats expose labels and extensions', () {
    expect(ConversionFormat.mp3.isAudio, isTrue);
    expect(ConversionFormat.mp4.isAudio, isFalse);
    expect(ConversionFormat.flac.extension, 'flac');
  });
}
