import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/media_converter.dart';

void main() {
  test(
    'conversion never chooses an existing output or the input filename',
    () async {
      final directory = Directory.systemTemp.createTempSync(
        'mediabrah-conversion-',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final input = File('${directory.path}/song.mp3')
        ..writeAsStringSync('original');
      final existing = File('${directory.path}/song (converted 1).mp3')
        ..writeAsStringSync('keep');
      final output = MediaConverter.outputFor(input.path, ConversionFormat.mp3);
      expect(output, endsWith('song (converted 2).mp3'));
      await expectLater(
        const MediaConverter().convert(
          inputPath: input.path,
          outputPath: existing.path,
          format: ConversionFormat.mp3,
        ),
        throwsA(isA<ConversionException>()),
      );
      expect(input.readAsStringSync(), 'original');
      expect(existing.readAsStringSync(), 'keep');
    },
  );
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
