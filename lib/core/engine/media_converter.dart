import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';

import 'engine_paths.dart';

/// Target formats offered by the local converter.
enum ConversionFormat {
  mp3('MP3', 'mp3', true),
  m4a('M4A (AAC)', 'm4a', true),
  aac('AAC', 'aac', true),
  opus('OPUS', 'opus', true),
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

  static List<ConversionFormat> get supportedFormats => ConversionFormat.values
      .where((format) => !Platform.isAndroid || format.isAudio)
      .toList();

  /// Selects a fresh output name without overwriting the source or another file.
  static String outputFor(String inputPath, ConversionFormat format) {
    final base = p.withoutExtension(inputPath);
    var target = '$base.${format.extension}';
    var suffix = 1;
    while (File(target).existsSync() || p.equals(target, inputPath)) {
      target = '$base (converted $suffix).${format.extension}';
      suffix++;
    }
    return target;
  }

  static List<String> buildArgs({
    required String inputPath,
    required String outputPath,
    required ConversionFormat format,
  }) {
    final output = switch (format) {
      ConversionFormat.mp3 => ['-vn', '-c:a', 'libmp3lame', '-b:a', '192k'],
      ConversionFormat.m4a => ['-vn', '-c:a', 'aac', '-b:a', '192k'],
      ConversionFormat.aac => [
        '-vn',
        '-c:a',
        'aac',
        '-b:a',
        '192k',
        '-f',
        'adts',
      ],
      ConversionFormat.opus => ['-vn', '-c:a', 'libopus', '-b:a', '192k'],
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
    final input = File(inputPath);
    if (!input.existsSync()) {
      throw const ConversionException('That file is not on disk anymore.');
    }

    if (Platform.isAndroid && !format.isAudio) {
      throw const ConversionException(
        'Video conversion is available on Windows.',
      );
    }
    final target = outputPath ?? outputFor(input.path, format);
    if (p.equals(target, input.path) || File(target).existsSync()) {
      throw const ConversionException(
        'The output already exists. Choose a new filename.',
      );
    }
    final binary = ffmpegPath ?? EnginePaths.ffmpegPath;
    if (!Platform.isAndroid && !File(binary).existsSync()) {
      throw const ConversionException(
        'FFmpeg is missing. Re-run the engine setup or update yt-dlp.',
      );
    }
    await Directory(p.dirname(target)).create(recursive: true);
    final staging = await Directory(p.dirname(target))
        .createTemp('.mediabrah-convert-');
    try {
      final temporary = File(
        p.join(staging.path, 'output.${format.extension}'),
      );
      final args = buildArgs(
        inputPath: input.path,
        outputPath: temporary.path,
        format: format,
      );
      if (Platform.isAndroid) {
        final session = await FFmpegKit.executeWithArguments(args);
        if (!ReturnCode.isSuccess(await session.getReturnCode())) {
          throw const ConversionException(
            'FFmpeg could not convert that file.',
          );
        }
      } else {
        final result = await Process.run(binary, args);
        if (result.exitCode != 0) {
          final error = result.stderr.toString().trim();
          throw ConversionException(
            error.isEmpty ? 'FFmpeg could not convert that file.' : error,
          );
        }
      }
      if (!await temporary.exists() || await temporary.length() == 0) {
        throw const ConversionException('Conversion produced no media.');
      }
      if (await File(target).exists()) {
        throw const ConversionException(
          'The output filename is now in use. Try again.',
        );
      }
      return await temporary.rename(target);
    } finally {
      try {
        await staging.delete(recursive: true);
      } on FileSystemException {
        // Conversion results must not be hidden by temporary cleanup failures.
      }
    }
  }
}
