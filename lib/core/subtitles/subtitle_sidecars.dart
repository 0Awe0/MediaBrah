import 'dart:io';

import 'package:path/path.dart' as p;

import 'subtitle_parser.dart';

/// Reads the sidecars used by both download engines. yt-dlp names subtitles
/// `track.en.srt`, while local files can also use the plain `track.srt`.
abstract final class SubtitleSidecars {
  static final _languageSuffix = RegExp(
    r'^([a-z]{2,3}(?:[-_][a-z0-9]{2,8})*)(\.auto)?\.(srt|vtt)$',
    caseSensitive: false,
  );

  static Future<List<SubtitleCue>> read(String mediaPath) async {
    if (mediaPath.isEmpty) return const [];
    final base = p.withoutExtension(mediaPath);
    for (final extension in ['srt', 'vtt']) {
      final cues = await _readFile(File('$base.$extension'));
      if (cues.isNotEmpty) return cues;
    }

    final prefix = '${p.basename(base)}.';
    final matches = <({File file, int rank})>[];
    try {
      await for (final entity in Directory(
        p.dirname(base),
      ).list(followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!name.startsWith(prefix)) continue;
        final match = _languageSuffix.firstMatch(name.substring(prefix.length));
        if (match == null) continue;
        final language = match[1]!.toLowerCase().split(RegExp('[-_]')).first;
        final rank =
            (language == 'en' ? 0 : 4) +
            (match[2] == null ? 0 : 2) +
            (match[3]!.toLowerCase() == 'srt' ? 0 : 1);
        matches.add((file: entity, rank: rank));
      }
    } on FileSystemException {
      return const [];
    }
    matches.sort((a, b) {
      final priority = a.rank.compareTo(b.rank);
      return priority != 0 ? priority : a.file.path.compareTo(b.file.path);
    });
    for (final match in matches) {
      final cues = await _readFile(match.file);
      if (cues.isNotEmpty) return cues;
    }
    return const [];
  }

  static Future<List<SubtitleCue>> _readFile(File file) async {
    try {
      if (await file.length() <= 4 * 1024 * 1024) {
        return SubtitleParser.parse(await file.readAsString());
      }
    } on FileSystemException {
      // The media folder may be unavailable or the sidecar may be missing.
    } on FormatException {
      // Try the next sidecar when a file cannot be decoded.
    }
    return const [];
  }
}
