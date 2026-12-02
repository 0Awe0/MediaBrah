import 'dart:convert';

import '../models/media_item.dart';
import '../models/playlist.dart';

/// A playlist item read from an M3U or JSON file. Paths may be absolute local
/// paths or original URLs; the importer matches them against the library.
class ImportedPlaylistEntry {
  const ImportedPlaylistEntry({
    required this.title,
    this.path,
    this.sourceUrl,
    this.durationSeconds,
  });

  final String title;
  final String? path;
  final String? sourceUrl;
  final int? durationSeconds;
}

class ImportedPlaylist {
  const ImportedPlaylist({
    required this.name,
    this.description,
    this.entries = const <ImportedPlaylistEntry>[],
  });

  final String name;
  final String? description;
  final List<ImportedPlaylistEntry> entries;
}

/// Encodes and decodes playlists as M3U or JSON. Pure Dart so the formats are
/// covered by tests without touching the filesystem.
abstract final class PlaylistTransfer {
  static String toJson(Playlist playlist, List<MediaItem> items) {
    final payload = <String, dynamic>{
      'name': playlist.name,
      'description': playlist.description,
      'items': [
        for (final item in items)
          <String, dynamic>{
            'title': item.title,
            'path': item.localPath,
            'sourceUrl': item.sourceUrl,
            'durationSeconds': item.durationSeconds,
          },
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static String toM3u(Playlist playlist, List<MediaItem> items) {
    final buffer = StringBuffer('#EXTM3U\n');
    buffer.writeln('#PLAYLIST:${playlist.name}');
    for (final item in items) {
      final seconds = item.durationSeconds ?? -1;
      buffer.writeln('#EXTINF:$seconds,${item.title}');
      buffer.writeln(item.localPath.isNotEmpty ? item.localPath : item.title);
    }
    return buffer.toString();
  }

  /// Accepts either the JSON envelope written by [toJson] or a bare list of
  /// entries.
  static ImportedPlaylist fromJson(String source) {
    final decoded = jsonDecode(source);
    Map<String, dynamic> map;
    if (decoded is List) {
      map = <String, dynamic>{'name': 'Imported mixtape', 'items': decoded};
    } else if (decoded is Map<String, dynamic>) {
      map = decoded;
    } else {
      throw const FormatException('That does not look like a playlist.');
    }

    final rawItems = map['items'];
    final entries = <ImportedPlaylistEntry>[];
    if (rawItems is List) {
      for (final raw in rawItems) {
        if (raw is String) {
          entries.add(ImportedPlaylistEntry(title: raw, path: raw));
        } else if (raw is Map) {
          final title =
              (raw['title'] ?? raw['name'] ?? raw['path'] ?? 'Untitled')
                  .toString();
          entries.add(
            ImportedPlaylistEntry(
              title: title,
              path: raw['path']?.toString(),
              sourceUrl: raw['sourceUrl']?.toString(),
              durationSeconds: (raw['durationSeconds'] as num?)?.toInt(),
            ),
          );
        }
      }
    }

    return ImportedPlaylist(
      name: (map['name'] ?? 'Imported mixtape').toString(),
      description: map['description']?.toString(),
      entries: entries,
    );
  }

  static ImportedPlaylist fromM3u(String source) {
    final lines = const LineSplitter().convert(source);
    final entries = <ImportedPlaylistEntry>[];
    String? pendingTitle;
    int? pendingDuration;
    String? playlistName;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#PLAYLIST:')) {
        playlistName = line.substring('#PLAYLIST:'.length).trim();
        continue;
      }
      if (line.startsWith('#EXTINF:')) {
        final body = line.substring('#EXTINF:'.length);
        final comma = body.indexOf(',');
        if (comma >= 0) {
          pendingDuration = int.tryParse(body.substring(0, comma).trim());
          pendingTitle = body.substring(comma + 1).trim();
        } else {
          pendingTitle = body.trim();
        }
        continue;
      }
      if (line.startsWith('#')) continue;

      entries.add(
        ImportedPlaylistEntry(
          title: pendingTitle ?? line.split(RegExp(r'[/\\]')).last,
          path: _looksLikeUrl(line) ? null : line,
          sourceUrl: _looksLikeUrl(line) ? line : null,
          durationSeconds: pendingDuration,
        ),
      );
      pendingTitle = null;
      pendingDuration = null;
    }

    return ImportedPlaylist(
      name: playlistName ?? 'Imported mixtape',
      entries: entries,
    );
  }

  /// Guesses the format from the content.
  static ImportedPlaylist decode(String source) {
    final trimmed = source.trimLeft();
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      return fromJson(trimmed);
    }
    return fromM3u(source);
  }

  static bool _looksLikeUrl(String value) =>
      value.startsWith('http://') || value.startsWith('https://');
}
