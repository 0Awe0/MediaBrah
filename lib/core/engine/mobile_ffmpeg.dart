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
  static Future<void> mergeVideo(
    String video,
    String audio,
    String output, {
    required bool Function() isStopped,
    required void Function(int?) onSession,
  }) async {
    if (isStopped()) return;
    final completed = Completer<bool>();
    final session = await FFmpegKit.executeWithArgumentsAsync(
      mergeArguments(video, audio, output),
      (session) async {
        completed.complete(ReturnCode.isSuccess(await session.getReturnCode()));
      },
    );
    final id = session.getSessionId();
    onSession(id);
    try {
      if (isStopped() && id != null) await FFmpegKit.cancel(id);
      final success = await completed.future;
      if (isStopped()) return;
      if (!success) throw StateError('Could not combine the video and audio.');
      final info = (await FFprobeKit.getMediaInformation(output))
          .getMediaInformation();
      final streams = info?.getStreams() ?? [];
      if (!streams.any((s) => s.getType() == 'video') ||
          !streams.any((s) => s.getType() == 'audio')) {
        throw StateError('The combined video is missing video or sound.');
      }
    } finally {
      onSession(null);
    }
  }

  static List<String> mergeArguments(
    String video,
    String audio,
    String output,
  ) => [
    '-y',
    '-i',
    video,
    '-i',
    audio,
    '-map',
    '0:v:0',
    '-map',
    '1:a:0',
    '-c',
    'copy',
    '-movflags',
    '+faststart',
    output,
  ];

  /// Extracts audio from a temporary muxed download. The caller owns cleanup
  /// and publishes the validated result only after this method succeeds.
  static Future<String> extractAudio(
    String inputPath, {
    required String? format,
    int? bitrateKbps,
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
        bitrateKbps: bitrateKbps,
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

  /// Cuts [inputPath] to the requested section and replaces it in place.
  ///
  /// Android downloads the whole stream first, so the clip is applied with
  /// FFmpeg afterwards. Stream-copied cuts can only begin at a keyframe, so
  /// clips are re-encoded to make the requested boundaries accurate. Returns
  /// null when FFmpeg cannot produce a valid trimmed file or playback is being
  /// stopped; the original is left untouched in that case.
  static Future<String?> trimClip(
    String inputPath, {
    Duration? start,
    Duration? end,
    required bool Function() isStopped,
    required void Function(int?) onSession,
  }) async {
    if (!Platform.isAndroid) return null;
    final from = start ?? Duration.zero;
    if (from <= Duration.zero && end == null) return inputPath;
    if (end != null && end <= from) return null;
    if (isStopped()) return null;

    Directory? staging;
    try {
      staging = await Directory(p.dirname(inputPath))
          .createTemp('.mediabrah-clip-');
      final staged = p.join(staging.path, 'clip${p.extension(inputPath)}');
      final completed = Completer<bool>();
      final session = await FFmpegKit.executeWithArgumentsAsync(
        trimArguments(inputPath, staged, start: start, end: end),
        (session) async {
          completed.complete(
            ReturnCode.isSuccess(await session.getReturnCode()),
          );
        },
      );
      final id = session.getSessionId();
      onSession(id);
      if (isStopped() && id != null) await FFmpegKit.cancel(id);
      try {
        if (!await completed.future || isStopped()) return null;
      } finally {
        onSession(null);
      }

      final output = File(staged);
      if (!await output.exists() || await output.length() == 0) return null;
      final info = (await FFprobeKit.getMediaInformation(staged))
          .getMediaInformation();
      final streams = info?.getStreams();
      if (streams == null || streams.isEmpty) return null;

      if (isStopped()) return null;
      await output.rename(inputPath);
      return inputPath;
    } catch (_) {
      return null;
    } finally {
      if (staging != null) {
        try {
          await staging.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  static List<String> trimArguments(
    String input,
    String output, {
    Duration? start,
    Duration? end,
  }) {
    final from = start ?? Duration.zero;
    final length = end == null ? null : end - from;
    final extension = p.extension(output).replaceFirst('.', '').toLowerCase();
    final audioCodec = switch (extension) {
      'mp3' => 'libmp3lame',
      'm4a' || 'aac' || 'mp4' || 'm4v' || 'mov' => 'aac',
      'opus' || 'webm' => 'libopus',
      'ogg' || 'oga' => 'libvorbis',
      'flac' => 'flac',
      'wav' => 'pcm_s16le',
      _ => 'aac',
    };
    final lossyAudio = const {
      'mp3',
      'm4a',
      'aac',
      'mp4',
      'm4v',
      'mov',
      'opus',
      'webm',
      'ogg',
      'oga',
    }.contains(extension);
    final videoContainer = const {'mp4', 'm4v', 'mov'}.contains(extension);
    return [
      '-y',
      if (from > Duration.zero) ...['-ss', _seconds(from)],
      '-i',
      input,
      if (length != null && length > Duration.zero) ...['-t', _seconds(length)],
      '-map',
      '0:v:0?',
      '-map',
      '0:a:0?',
      '-sn',
      '-dn',
      // The Android FFmpeg Kit audio build does not ship x264, so MPEG-4
      // video is used when a cut includes a video stream.
      if (videoContainer) ...[
        '-c:v',
        'mpeg4',
        '-q:v',
        '4',
        '-pix_fmt',
        'yuv420p',
      ],
      '-c:a',
      audioCodec,
      if (lossyAudio) ...['-b:a', '192k'],
      if (extension == 'mp4') ...['-movflags', '+faststart'],
      if (extension == 'aac') ...['-f', 'adts'],
      output,
    ];
  }

  static String _seconds(Duration value) =>
      (value.inMilliseconds / 1000).toStringAsFixed(3);

  static Future<void> cancelExtraction(int sessionId) =>
      FFmpegKit.cancel(sessionId);

  static List<String> extractionArguments(
    String input,
    String output, {
    required String? format,
    int? bitrateKbps,
    required String? sourceCodec,
    required String title,
    required String artist,
  }) {
    final normalized = format?.toLowerCase();
    // Keep a compatible AAC stream untouched when the user did not ask for a
    // specific bitrate; otherwise re-encode into the requested container.
    final canCopy =
        normalized == null ||
        (normalized == 'm4a' &&
            bitrateKbps == null &&
            (sourceCodec == 'aac' || sourceCodec == 'alac'));
    final codec = canCopy ? 'copy' : _codecFor(normalized, sourceCodec);
    final bitrate = !canCopy && _lossyFormat(normalized)
        ? (bitrateKbps ?? (normalized == 'mp3' ? 320 : 192))
        : null;
    return [
      '-y',
      '-i',
      input,
      '-map',
      '0:a:0',
      '-vn',
      '-sn',
      '-dn',
      '-c:a',
      codec,
      if (bitrate != null) ...['-b:a', '${bitrate}k'],
      if (normalized == 'aac') ...['-f', 'adts'],
      '-metadata',
      'title=$title',
      '-metadata',
      'artist=$artist',
      output,
    ];
  }

  /// FFmpeg codec for the requested container. `copy` keeps the source audio
  /// when the user picked "Original" or an unknown format.
  static String _codecFor(String? format, String? sourceCodec) {
    return switch (format?.toLowerCase()) {
      'mp3' => 'libmp3lame',
      'm4a' || 'aac' => 'aac',
      'opus' => 'libopus',
      'flac' => 'flac',
      'wav' => 'pcm_s16le',
      _ when sourceCodec != null && sourceCodec != 'none' => 'copy',
      _ => 'copy',
    };
  }

  static bool _lossyFormat(String? format) =>
      format == 'mp3' || format == 'm4a' || format == 'aac' || format == 'opus';

  /// Re-encodes [inputPath] into [format] beside the source and returns the new
  /// path, or null on failure. The source is kept until output is verified.
  static Future<String?> convertToFormat(
    String inputPath, {
    required String format,
    int? bitrateKbps,
    String? title,
    String? artist,
  }) async {
    if (!Platform.isAndroid) return null;
    final normalized = format.toLowerCase();
    final base = p.withoutExtension(inputPath);
    if (p.equals(inputPath, '$base.$normalized') && bitrateKbps == null) {
      return inputPath;
    }
    // Never replace an unrelated file that happens to share the stem.
    var outputPath = '$base.$normalized';
    if (!p.equals(inputPath, outputPath)) {
      var suffix = 1;
      while (await File(outputPath).exists()) {
        outputPath = '$base ($suffix++).$normalized';
      }
    }

    // FFmpeg cannot overwrite its input. Stage on the same filesystem so a
    // verified file can replace the source only after encoding has completed.
    final staging = await Directory(p.dirname(inputPath))
        .createTemp('.mediabrah-convert-');
    final stagedPath = p.join(staging.path, 'audio.$normalized');
    final codec = _codecFor(normalized, null);
    final bitrate = _lossyFormat(normalized)
        ? (bitrateKbps ?? (normalized == 'mp3' ? 320 : 192))
        : null;
    final args = <String>[
      '-y',
      '-i',
      inputPath,
      '-map',
      '0:a:0',
      '-vn',
      '-sn',
      '-dn',
      '-c:a',
      codec,
      if (bitrate != null) ...['-b:a', '${bitrate}k'],
      if (normalized == 'aac') ...['-f', 'adts'],
      if (title != null && title.trim().isNotEmpty) ...[
        '-metadata',
        'title=${title.trim()}',
      ],
      if (artist != null && artist.trim().isNotEmpty) ...[
        '-metadata',
        'artist=${artist.trim()}',
      ],
      stagedPath,
    ];

    try {
      final session = await FFmpegKit.executeWithArguments(args);
      final returnCode = await session.getReturnCode();
      if (!ReturnCode.isSuccess(returnCode)) return null;
      final output = File(stagedPath);
      if (!await output.exists() || await output.length() == 0) return null;
      final info = (await FFprobeKit.getMediaInformation(stagedPath))
          .getMediaInformation();
      final streams = info?.getStreams();
      if (streams == null ||
          !streams.any((s) => s.getType() == 'audio') ||
          streams.any((s) => s.getType() == 'video')) {
        return null;
      }
      await output.rename(outputPath);
      if (!p.equals(inputPath, outputPath)) {
        try {
          await File(inputPath).delete();
        } catch (_) {}
      }
      return outputPath;
    } catch (_) {
      return null;
    } finally {
      try {
        await staging.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// Converts [inputPath] to MP3 beside the source and returns the new path.
  /// Returns null when FFmpeg is unavailable or the conversion fails.
  static Future<String?> convertToMp3(
    String inputPath, {
    int bitrateKbps = 320,
    String? title,
    String? artist,
  }) => convertToFormat(
    inputPath,
    format: 'mp3',
    bitrateKbps: bitrateKbps.clamp(96, 320),
    title: title,
    artist: artist,
  );

  /// Copies audio into an M4A container when the selected stream is WebM/Opus
  /// but the user picked an M4A preset. Returns null when conversion fails.
  static Future<String?> convertToM4a(String inputPath) =>
      convertToFormat(inputPath, format: 'm4a', bitrateKbps: 192);
}
