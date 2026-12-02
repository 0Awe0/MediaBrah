import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'engine_paths.dart';

/// Extracts duration and thumbnail from a local media file using ffprobe.
Future<LocalMediaInfo?> extractLocalMediaInfo(String filePath) async {
  if (!File(filePath).existsSync()) return null;
  if (!EnginePaths.hasFfmpeg) return null;

  try {
    // Use ffprobe to get format info (duration) and extract thumbnail
    final ffprobe = EnginePaths.ffprobePath;
    final result = await Process.run(ffprobe, [
      '-v',
      'error',
      '-show_entries',
      'format=duration:stream=codec_type,codec_name,width,height,disposition:stream_tags=title,artist,album,date',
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

    // Find video stream for thumbnail
    String? thumbnailPath;
    if (streams != null) {
      for (final stream in streams) {
        if (stream['codec_type'] == 'video' &&
            stream['disposition'] is Map &&
            (stream['disposition']['attached_pic'] == 1 ||
                stream['disposition']['cover_art'] == 1)) {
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
    outputPath,
  ], runInShell: false);

  // Ignore errors - thumbnail is optional
}

/// Extracts duration and thumbnail from a local media file using ffprobe.
class LocalMediaInfo {
  const LocalMediaInfo({this.duration, this.thumbnailPath});

  final double? duration;
  final String? thumbnailPath;

  int? get durationSeconds => duration?.round();
}
