import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';
import 'package:path/path.dart' as p;

/// Thin wrapper around FFmpeg Kit for Android.
///
/// Windows ships standalone FFmpeg binaries and keeps using
/// `MediaConverter`/yt-dlp, so this class is only called on Android. It lets
/// the Android downloader produce real MP3 files (and embed tags) instead of
/// only saving the raw M4A/WebM stream.
abstract final class MobileFfmpeg {
  /// Converts [inputPath] to MP3 beside the source and returns the new path.
  /// Returns null when FFmpeg is unavailable or the conversion fails.
  static Future<String?> convertToMp3(
    String inputPath, {
    int bitrateKbps = 320,
    String? title,
    String? artist,
  }) async {
    if (!Platform.isAndroid) return null;

    final outputPath = '${p.withoutExtension(inputPath)}.mp3';
    final safeBitrate = bitrateKbps.clamp(96, 320);
    final args = <String>[
      '-y',
      '-i',
      inputPath,
      '-vn',
      '-c:a',
      'libmp3lame',
      '-b:a',
      '${safeBitrate}k',
      if (title != null && title.trim().isNotEmpty) ...[
        '-metadata',
        'title=${title.trim()}',
      ],
      if (artist != null && artist.trim().isNotEmpty) ...[
        '-metadata',
        'artist=${artist.trim()}',
      ],
      outputPath,
    ];

    try {
      final session = await FFmpegKit.executeWithArguments(args);
      final returnCode = await session.getReturnCode();
      if (!ReturnCode.isSuccess(returnCode)) return null;
      if (!await File(outputPath).exists()) return null;
      if (!p.equals(inputPath, outputPath)) {
        try {
          await File(inputPath).delete();
        } catch (_) {}
      }
      return outputPath;
    } catch (_) {
      return null;
    }
  }

  /// Copies audio into an M4A container when the selected stream is WebM/Opus
  /// but the user picked an M4A preset. Returns null when conversion fails.
  static Future<String?> convertToM4a(String inputPath) async {
    if (!Platform.isAndroid) return null;
    final outputPath = '${p.withoutExtension(inputPath)}.m4a';
    if (p.equals(inputPath, outputPath)) return inputPath;
    try {
      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i',
        inputPath,
        '-vn',
        '-c:a',
        'aac',
        '-b:a',
        '192k',
        outputPath,
      ]);
      final returnCode = await session.getReturnCode();
      if (!ReturnCode.isSuccess(returnCode)) return null;
      if (!await File(outputPath).exists()) return null;
      try {
        await File(inputPath).delete();
      } catch (_) {}
      return outputPath;
    } catch (_) {
      return null;
    }
  }
}
