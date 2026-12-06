import 'dart:convert';
import 'dart:io';

import '../models/media_item.dart';
import 'lrc_parser.dart';

abstract final class TrackLyrics {
  static const _maxBytes = 256 * 1024;
  static const _timeout = Duration(seconds: 8);

  static Future<String?> read(MediaItem item) async {
    final path = LrcParser.companionPath(item.localPath);
    if (path != null) {
      try {
        final file = File(path);
        if (await file.length() <= _maxBytes) {
          final text = (await file.readAsString()).trim();
          if (text.isNotEmpty) return text;
        }
      } on FileSystemException {
        // Fall back to embedded lyrics when the sidecar is missing or unreadable.
      } on FormatException {
        // A malformed sidecar must not hide embedded lyrics.
      }
    }
    return item.audioTags?.lyrics;
  }

  /// An exact lookup sends only track metadata to LRCLIB.
  static Uri? lookupUri(MediaItem item) {
    var title = item.title.trim();
    var artist = item.audioTags?.artist ?? item.audioTags?.albumArtist;
    final sourceTitle =
        item.sourceUrl != null &&
        (item.audioTags?.title == null ||
            artist == null ||
            artist == item.channel);
    if (sourceTitle || (artist == null && item.audioTags?.title == null)) {
      title = title
          .replaceFirst(
            RegExp(
              r'\s*[\[(](?:official (?:music )?video|official audio|lyric video|lyrics)[\])]\s*$',
              caseSensitive: false,
            ),
            '',
          )
          .trim();
      final separator = title.indexOf(' - ');
      if (separator > 0 && (artist == null || artist == item.channel)) {
        artist = title.substring(0, separator).trim();
        title = title.substring(separator + 3).trim();
      }
    }
    artist ??= item.channel;
    artist = artist?.replaceFirst(RegExp(r' - Topic$'), '').trim();
    if (title.isEmpty ||
        artist == null ||
        artist.isEmpty ||
        artist == 'Unknown channel') {
      return null;
    }
    final album = item.audioTags?.album;
    final duration = item.durationSeconds;
    return Uri.https('lrclib.net', '/api/get', {
      'track_name': title,
      'artist_name': artist,
      'album_name': ?album,
      if (duration != null && duration > 0) 'duration': '$duration',
    });
  }

  static Future<String?> find(MediaItem item) async {
    final uri = lookupUri(item);
    if (uri == null) return null;
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      return await _request(
        client,
        uri,
        item.durationSeconds,
      ).timeout(_timeout);
    } finally {
      client.close(force: true);
    }
  }

  static Future<String?> _request(
    HttpClient client,
    Uri uri,
    int? duration,
  ) async {
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(
      HttpHeaders.userAgentHeader,
      'MediaBrah (lyrics lookup)',
    );
    final response = await request.close();
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Lyrics lookup failed (${response.statusCode}).');
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      if (bytes.length + chunk.length > _maxBytes) {
        throw const FormatException('Lyrics response is too large.');
      }
      bytes.addAll(chunk);
    }
    final result = jsonDecode(utf8.decode(bytes));
    if (result is! Map || result['instrumental'] == true) return null;
    final matchedDuration = result['duration'];
    if (duration != null &&
        matchedDuration is num &&
        (matchedDuration - duration).abs() > 3) {
      return null;
    }
    for (final key in ['syncedLyrics', 'plainLyrics']) {
      final text = result[key];
      if (text is String && text.trim().isNotEmpty) return text.trim();
    }
    return null;
  }

  static Future<void> save(MediaItem item, String text) async {
    final path = LrcParser.companionPath(item.localPath);
    if (path == null || !await File(item.localPath).exists()) return;
    final file = File(path);
    try {
      await file.create(exclusive: true);
    } on FileSystemException {
      if (await file.exists()) return;
      rethrow;
    }
    try {
      await file.writeAsString(text, flush: true);
    } catch (_) {
      await file.delete();
      rethrow;
    }
  }
}
