import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';
import 'package:ffmpeg_kit_flutter_new_audio/ffprobe_kit.dart';
import 'package:path/path.dart' as p;

/// Thin wrapper around FFmpeg Kit for Android.
///
/// Windows ships standalone FFmpeg binaries and keeps using
/// `MediaConverter`/yt-dlp, so this class is only called on Android. It lets
/// the Android downloader produce real MP3 files (and embed tags) instead of
/// only saving the raw M4A/WebM stream.
abstract final class MobileFfmpeg {
  /// Extracts audio from a temporary muxed download. The caller owns cleanup
  /// and publishes the validated result only after this method succeeds.
  static Future<String> extractAudio(
    String inputPath, {
    required String? format,
    required String title,
    required String artist,
    required bool Function() isStopped,
    required void Function(int?) onSession,
  }) async {
    final info = (await FFprobeKit.getMediaInformation(inputPath))
        .getMediaInformation();
    final audio = info
        ?.getStreams()
        .where((stream) => stream.getType() == 'audio')
        .firstOrNull;
    if (audio == null) {
      throw StateError('The downloaded video contains no audio.');
    }
    final codec = audio.getCodec();
    final extension =
        format ??
        switch (codec) {
          'aac' || 'alac' => 'm4a',
          'mp3' => 'mp3',
          'opus' => 'opus',
          'vorbis' => 'ogg',
          'flac' => 'flac',
          _ => throw StateError('Cannot preserve source audio codec: $codec'),
        };
    final output = p.join(p.dirname(inputPath), 'audio.$extension');
    if (isStopped()) throw StateError('Audio extraction cancelled.');
    final completed = Completer<bool>();
    final session = await FFmpegKit.executeWithArgumentsAsync(
      extractionArguments(
        inputPath,
        output,
        format: format,
        sourceCodec: codec,
        title: title,
        artist: artist,
      ),
      (session) async {
        completed.complete(ReturnCode.isSuccess(await session.getReturnCode()));
      },
    );
    final id = session.getSessionId();
    onSession(id);
    if (isStopped() && id != null) await FFmpegKit.cancel(id);
    try {
      if (!await completed.future || isStopped()) {
        throw StateError('Audio extraction failed or was cancelled.');
      }
    } finally {
      onSession(null);
    }
    final result = File(output);
    if (!await result.exists() || await result.length() == 0) {
      throw StateError('FFmpeg produced no audio.');
    }
    final verified = (await FFprobeKit.getMediaInformation(output))
        .getMediaInformation();
    final streams = verified?.getStreams();
    if (streams == null ||
        !streams.any((s) => s.getType() == 'audio') ||
        streams.any((s) => s.getType() == 'video')) {
      throw StateError('Extracted audio could not be verified.');
    }
    return output;
  }

  static Future<void> cancelExtraction(int sessionId) =>
      FFmpegKit.cancel(sessionId);

  static List<String> extractionArguments(
    String input,
    String output, {
    required String? format,
    required String? sourceCodec,
    required String title,
    required String artist,
  }) => [
    '-y',
    '-i',
    input,
    '-map',
    '0:a:0',
    '-vn',
    '-sn',
    '-dn',
    '-c:a',
    if (format == 'mp3')
      'libmp3lame'
    else if (format == 'm4a' && sourceCodec != 'aac' && sourceCodec != 'alac')
      'aac'
    else
      'copy',
    if (format == 'mp3') ...['-b:a', '320k'],
    if (format == 'm4a' && sourceCodec != 'aac' && sourceCodec != 'alac') ...[
      '-b:a',
      '192k',
    ],
    '-metadata',
    'title=$title',
    '-metadata',
    'artist=$artist',
    output,
  ];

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
