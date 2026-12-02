import 'dart:io';

import 'package:path/path.dart' as p;

import 'engine_paths.dart';

/// Target formats offered by the local converter.
enum ConversionFormat {
  mp3('MP3', 'mp3', true),
  m4a('M4A (AAC)', 'm4a', true),
  wav('WAV', 'wav', true),
  flac('FLAC', 'flac', true),
  mp4('MP4 (H.264)', 'mp4', false),
  webm('WebM (VP9)', 'webm', false);

  const ConversionFormat(this.label, this.extension, this.isAudio);

  final String label;
  final String extension;
  final bool isAudio;
}

class ConversionException implements Exception {
  const ConversionException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// FFmpeg-backed conversion of local files. Arguments are built by a pure
/// function so they can be tested without invoking a process.
class MediaConverter {
  const MediaConverter({this.ffmpegPath});

  final String? ffmpegPath;

  static List<String> buildArgs({
    required String inputPath,
    required String outputPath,
    required ConversionFormat format,
  }) {
    final output = switch (format) {
      ConversionFormat.mp3 => ['-vn', '-c:a', 'libmp3lame', '-b:a', '192k'],
      ConversionFormat.m4a => ['-vn', '-c:a', 'aac', '-b:a', '192k'],
      ConversionFormat.wav => ['-vn', '-c:a', 'pcm_s16le'],
      ConversionFormat.flac => ['-vn', '-c:a', 'flac'],
      ConversionFormat.mp4 => [
        '-c:v',
        'libx264',
        '-preset',
        'medium',
        '-crf',
        '23',
        '-c:a',
        'aac',
        '-b:a',
        '160k',
      ],
      ConversionFormat.webm => [
        '-c:v',
        'libvpx-vp9',
        '-crf',
        '30',
        '-b:v',
        '0',
        '-c:a',
        'libopus',
      ],
    };
    return ['-y', '-i', inputPath, ...output, outputPath];
  }

  /// Converts [inputPath] to [format], writing beside the source unless
  /// [outputPath] is given. Returns the new file.
  Future<File> convert({
    required String inputPath,
    required ConversionFormat format,
    String? outputPath,
  }) async {
    final binary = ffmpegPath ?? EnginePaths.ffmpegPath;
    if (!File(binary).existsSync()) {
      throw const ConversionException(
        'FFmpeg is missing. Re-run the engine setup or update yt-dlp.',
      );
    }

    final input = File(inputPath);
    if (!input.existsSync()) {
      throw const ConversionException('That file is not on disk anymore.');
    }

    var target =
        outputPath ?? '${p.withoutExtension(input.path)}.${format.extension}';
    if (p.equals(target, input.path)) {
      target =
          '${p.withoutExtension(input.path)} (converted).${format.extension}';
    }
    final result = await Process.run(binary, [
      ...buildArgs(inputPath: input.path, outputPath: target, format: format),
    ]);

    if (result.exitCode != 0) {
      final error = result.stderr.toString().trim();
      throw ConversionException(
        error.isEmpty ? 'FFmpeg could not convert that file.' : error,
      );
    }
    return File(target);
  }
}
