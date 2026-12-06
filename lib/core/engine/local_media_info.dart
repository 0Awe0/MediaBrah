import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:ffmpeg_kit_flutter_new_audio/ffprobe_kit.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/audio_tags.dart';
import '../models/media_item.dart';
import '../storage/storage_paths.dart';
import 'engine_paths.dart';

const _native = MethodChannel('mediabrah/native');
const _maxCoverBytes = 8 * 1024 * 1024;

/// Reads local tags without changing the original media file.
Future<LocalMediaInfo?> extractLocalMediaInfo(String filePath) async {
  try {
    final file = File(filePath);
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file) return null;
    final isMp3 = p.extension(filePath).toLowerCase() == '.mp3';
    final probe = Platform.isAndroid
        ? await _probeAndroid(filePath)
        : await _probeDesktop(filePath);
    if (probe == null || probe['format'] is! Map) return null;

    final format = probe['format'] as Map<Object?, Object?>;
    final rawDuration = double.tryParse('${format['duration']}');
    final tags = switch (format['tags']) {
      final Map<Object?, Object?> values when isMp3 => AudioTags.fromMap(
        values,
      ),
      _ => null,
    };
    final cover = await _readCover(file, stat, probe['streams'], isMp3: isMp3);

    return LocalMediaInfo(
      duration: rawDuration != null && rawDuration.isFinite && rawDuration > 0
          ? rawDuration
          : null,
      audioTags: tags?.isEmpty == false ? tags : null,
      thumbnailPath: cover,
    );
  } catch (_) {
    return null;
  }
}

Future<Map<Object?, Object?>?> _probeAndroid(String path) async {
  final session = await FFprobeKit.getMediaInformation(path);
  return session.getMediaInformation()?.getAllProperties();
}

Future<Map<Object?, Object?>?> _probeDesktop(String path) async {
  final ffprobe = EnginePaths.ffprobePath;
  if (!await File(ffprobe).exists()) return null;
  final result = await Process.run(ffprobe, [
    '-v',
    'error',
    '-show_entries',
    'format=duration:format_tags:stream=index,codec_type,codec_name:stream_disposition',
    '-of',
    'json',
    path,
  ], runInShell: false);
  return result.exitCode == 0
      ? jsonDecode(result.stdout.toString()) as Map<Object?, Object?>
      : null;
}

Future<String?> _readCover(
  File file,
  FileStat stat,
  Object? streams, {
  required bool isMp3,
}) async {
  try {
    if (Platform.isAndroid && !isMp3) return null;
    final key = sha256.convert(
      utf8.encode(
        '${file.absolute.path}\u0000${stat.modified.microsecondsSinceEpoch}\u0000${stat.size}',
      ),
    );
    final cache = Directory(
      p.join(StoragePaths.appDataDirSync().path, 'cover-art'),
    );
    for (final ext in ['jpg', 'png', 'webp']) {
      final cached = File(p.join(cache.path, '$key.$ext'));
      if (await cached.exists()) return cached.path;
    }

    if (Platform.isAndroid) {
      final bytes = await _native.invokeMethod<Uint8List>(
        'readMp3Cover',
        file.path,
      );
      if (bytes == null || bytes.length > _maxCoverBytes) return null;
      final ext = _imageExtension(bytes);
      if (ext == null) return null;
      return await _cacheCover(cache, '$key.$ext', (output) async {
        await output.writeAsBytes(bytes, flush: true);
        return true;
      });
    }

    if (streams is! List || !EnginePaths.hasFfmpeg) return null;
    for (final stream in streams.whereType<Map<Object?, Object?>>()) {
      final disposition = stream['disposition'];
      final index = stream['index'];
      if (stream['codec_type'] != 'video' ||
          disposition is! Map ||
          disposition['attached_pic'] != 1 ||
          index is! int) {
        continue;
      }
      final ext = switch (stream['codec_name']) {
        'mjpeg' => 'jpg',
        'png' => 'png',
        'webp' => 'webp',
        _ => null,
      };
      if (ext == null) continue;
      final saved = await _cacheCover(cache, '$key.$ext', (output) async {
        final result = await Process.run(EnginePaths.ffmpegPath, [
          '-v',
          'error',
          '-nostdin',
          '-i',
          file.path,
          '-map',
          '0:$index',
          '-c:v',
          'copy',
          '-frames:v',
          '1',
          '-fs',
          '$_maxCoverBytes',
          '-f',
          'image2',
          '-update',
          '1',
          output.path,
        ], runInShell: false);
        return result.exitCode == 0;
      });
      if (saved != null) return saved;
    }
  } catch (_) {
    // Artwork must not prevent the song and tags from being imported.
  }
  return null;
}

String? _imageExtension(Uint8List bytes) {
  if (bytes.length < 12) return null;
  if (bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff) return 'jpg';
  if (bytes[0] == 0x89 &&
      ascii.decode(bytes.sublist(1, 4), allowInvalid: true) == 'PNG') {
    return 'png';
  }
  if (ascii.decode(bytes.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
      ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP') {
    return 'webp';
  }
  return null;
}

Future<String?> _cacheCover(
  Directory cache,
  String name,
  Future<bool> Function(File) write,
) async {
  await cache.create(recursive: true);
  final target = File(p.join(cache.path, name));
  final temp = await cache.createTemp('extract-');
  try {
    final staged = File(p.join(temp.path, name));
    if (!await write(staged)) return null;
    final stat = await staged.stat();
    if (stat.type != FileSystemEntityType.file ||
        stat.size == 0 ||
        stat.size > _maxCoverBytes) {
      return null;
    }
    try {
      await staged.rename(target.path);
    } on FileSystemException {
      // Another import may have cached this same cover already.
      if (!await target.exists()) rethrow;
    }
    return target.path;
  } finally {
    await temp.delete(recursive: true);
  }
}

class LocalMediaInfo {
  const LocalMediaInfo({this.duration, this.thumbnailPath, this.audioTags});

  final double? duration;
  final String? thumbnailPath;
  final AudioTags? audioTags;

  int? get durationSeconds => duration?.round();

  /// Enriches the current entry without changing identity or playback history.
  MediaItem applyTo(MediaItem item) {
    final duration = item.durationSeconds ?? durationSeconds;
    final cover = item.isMp3
        ? thumbnailPath ?? item.thumbnailPath
        : item.thumbnailPath ?? thumbnailPath;
    final tags = item.isMp3 ? audioTags : item.audioTags;
    if (duration == item.durationSeconds &&
        cover == item.thumbnailPath &&
        tags == item.audioTags) {
      return item;
    }
    return item.copyWith(
      durationSeconds: duration,
      thumbnailPath: cover,
      audioTags: tags,
      clearAudioTags: item.isMp3 && tags == null,
    );
  }
}
