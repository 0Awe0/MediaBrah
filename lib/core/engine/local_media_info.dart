import 'dart:convert';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_audio/ffprobe_kit.dart';
import 'package:path/path.dart' as p;

import 'engine_paths.dart';

/// Extracts duration and thumbnail from a local media file using ffprobe.
Future<LocalMediaInfo?> extractLocalMediaInfo(String filePath) async {
  if (!File(filePath).existsSync()) return null;
  if (Platform.isAndroid) return _extractAndroidInfo(filePath);
  if (!EnginePaths.hasFfmpeg) return null;

  try {
    // Use ffprobe to get format info (duration) and extract thumbnail
    final ffprobe = EnginePaths.ffprobePath;
    final result = await Process.run(ffprobe, [
      '-v',
      'error',
      '-show_entries',
      'format=duration',
      '-show_streams',
      '-of',
      'json',
      filePath,
    ], runInShell: false);

    if (result.exitCode != 0) {
      return null;
    }

    final json = jsonDecode(result.stdout.toString());
    final format = json['format'] as Map<String, dynamic>?;
    final streams = json['streams'] as List?;

    double? duration;
    if (format != null && format['duration'] != null) {
      duration = double.tryParse(format['duration'].toString());
    }

    // Find video stream with attached_pic disposition for thumbnail
    String? thumbnailPath;
    if (streams != null) {
      for (final stream in streams) {
        final disposition = stream['disposition'] as Map?;
        final attachedPic = disposition?['attached_pic'];
        final coverArt = disposition?['cover_art'];
        if (stream['codec_type'] == 'video' &&
            (attachedPic == 1 || coverArt == 1)) {
          // Extract attached cover art
          final ext = stream['codec_name']?.toString() ?? 'jpg';
          final outputPath = '${p.withoutExtension(filePath)}_cover.$ext';
          await _extractThumbnail(filePath, outputPath);
          if (File(outputPath).existsSync()) {
            thumbnailPath = outputPath;
          }
          break;
        }
      }
    }

    return LocalMediaInfo(duration: duration, thumbnailPath: thumbnailPath);
  } catch (_) {
    return null;
  }
}

/// Android uses the bundled FFmpeg Kit instead of external binaries. Only the
/// duration is read here; cover art is left out because the audio build does
/// not reliably decode embedded images.
Future<LocalMediaInfo?> _extractAndroidInfo(String filePath) async {
  try {
    final session = await FFprobeKit.getMediaInformation(filePath);
    final information = session.getMediaInformation();
    final rawDuration = information?.getDuration();
    if (rawDuration == null) return const LocalMediaInfo();
    final duration = double.tryParse(rawDuration);
    if (duration == null || duration <= 0) return const LocalMediaInfo();
    return LocalMediaInfo(duration: duration);
  } catch (_) {
    return null;
  }
}

Future<void> _extractThumbnail(String inputPath, String outputPath) async {
  final ffmpeg = EnginePaths.ffmpegPath;
  if (!File(ffmpeg).existsSync()) return;

  await Process.run(ffmpeg, [
    '-y',
    '-i',
    inputPath,
    '-an',
    '-vcodec',
    'copy',
    '-frames:v',
    '1',
    outputPath,
  ], runInShell: false);

  // Ignore errors - thumbnail is optional
}

/// Duration and optional thumbnail for a local media file.
class LocalMediaInfo {
  const LocalMediaInfo({this.duration, this.thumbnailPath});

  final double? duration;
  final String? thumbnailPath;

  int? get durationSeconds => duration?.round();
}
