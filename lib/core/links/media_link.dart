import 'package:material_ui/material_ui.dart';

/// Where a pasted link comes from. The downloader treats everything as a
/// generic yt-dlp URL, but the UI uses this to show the right badge, icon and
/// format defaults (music links default to audio, for example).
enum MediaSource { youtube, youtubeMusic, soundcloud, vimeo, direct, web }

/// A parsed, normalised media link. [uri] is the canonical URL handed to the
/// engine, so tracking parameters never leak into the download.
@immutable
class MediaLink {
  const MediaLink({
    required this.raw,
    required this.uri,
    required this.source,
    this.videoId,
    this.playlistId,
    this.startAt,
  });

  /// Exactly what the user pasted, kept for history and error messages.
  final String raw;

  /// The cleaned-up URL the engine should fetch.
  final Uri uri;

  final MediaSource source;

  /// Single-item id (YouTube video id, Vimeo id, …) when the link has one.
  final String? videoId;

  /// Playlist id when the link points at a collection.
  final String? playlistId;

  /// Playback start offset from `?t=` / `?start=`, used by the player.
  final Duration? startAt;

  bool get isPlaylist => playlistId != null;

  bool get isYouTube =>
      source == MediaSource.youtube || source == MediaSource.youtubeMusic;

  bool get isAudioSource =>
      source == MediaSource.youtubeMusic || source == MediaSource.soundcloud;

  /// Host without the `www.` noise, for display next to the paste bar.
  String get displayHost => uri.host.replaceFirst(RegExp(r'^www\.'), '');

  @override
  String toString() => 'MediaLink($source, $uri)';
}

/// Turns whatever the user pasted into a [MediaLink].
///
/// Accepts bare domains (`youtu.be/abc…`), full URLs, and extra whitespace or
/// surrounding text such as `"check this out: https://…"`. Throws a
/// [FormatException] with a friendly message when there is no usable link.
abstract final class MediaLinkParser {
  static final RegExp _youtubeId = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final RegExp _bareHost = RegExp(
    r'^(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}(?::\d+)?(?:[/?#]|$)',
  );
  static final RegExp _urlInText = RegExp(
    r'https?://[^\s<>"]+',
    caseSensitive: false,
  );
  static final RegExp _directFile = RegExp(
    r'\.(mp4|mkv|webm|mov|m4v|mp3|m4a|aac|flac|wav|opus|ogg)$',
    caseSensitive: false,
  );

  static MediaLink parse(String input) {
    final candidate = _extractUrl(input);
    if (candidate == null) {
      throw const FormatException(
        'That does not look like a link. Paste a video or audio URL.',
      );
    }

    final uri = _toUri(candidate);
    if (uri == null || uri.host.isEmpty) {
      throw const FormatException(
        'That link is missing a site address. Try copying it again.',
      );
    }

    final host = uri.host.toLowerCase();

    if (isYouTubeHost(host)) {
      return _youtube(uri, input.trim(), host);
    }
    if (host == 'soundcloud.com' || host.endsWith('.soundcloud.com')) {
      return MediaLink(
        raw: input.trim(),
        uri: _https(uri),
        source: MediaSource.soundcloud,
        playlistId: uri.path.contains('/sets/') ? uri.path : null,
      );
    }
    if (host == 'vimeo.com' ||
        host.endsWith('.vimeo.com') ||
        host == 'player.vimeo.com') {
      final id = _vimeoId(uri);
      return MediaLink(
        raw: input.trim(),
        uri: _https(uri),
        source: MediaSource.vimeo,
        videoId: id,
      );
    }

    final cleaned = _https(uri);
    return MediaLink(
      raw: input.trim(),
      uri: cleaned,
      source: isDirectFile(cleaned)
          ? MediaSource.direct
          : MediaSource.web,
    );
  }

  /// Finds a URL inside pasted text, or returns null when there is none.
  static String? _extractUrl(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final inText = _urlInText.firstMatch(trimmed);
    if (inText != null) return _trimTrailing(inText.group(0)!);

    for (final token in trimmed.split(RegExp(r'\s+'))) {
      final cleaned = _trimTrailing(token);
      if (_bareHost.hasMatch(cleaned)) return cleaned;
    }
    return null;
  }

  /// Drops sentence punctuation that commonly trails a pasted link.
  static String _trimTrailing(String value) {
    return value.replaceFirst(RegExp(r'''[)\].,;:!?"']+$'''), '');
  }

  static Uri? _toUri(String candidate) {
    final withScheme =
        candidate.startsWith(RegExp(r'https?://', caseSensitive: false))
        ? candidate
        : 'https://$candidate';
    final uri = Uri.tryParse(withScheme);
    if (uri == null) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    return uri;
  }

  static bool isDirectFile(Uri uri) => _directFile.hasMatch(uri.path);

  static bool isYouTubeHost(String host) {
    return host == 'youtu.be' ||
        host == 'youtube.com' ||
        host.endsWith('.youtube.com') ||
        host == 'youtube-nocookie.com' ||
        host.endsWith('.youtube-nocookie.com');
  }

  static MediaLink _youtube(Uri uri, String raw, String host) {
    final music = host == 'music.youtube.com';
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();

    String? videoId;
    if (host == 'youtu.be') {
      if (segments.isNotEmpty) videoId = segments.first;
    } else if (segments.isNotEmpty) {
      switch (segments.first) {
        case 'watch':
          videoId = uri.queryParameters['v'];
        case 'shorts':
        case 'live':
        case 'embed':
        case 'v':
        case 'e':
          if (segments.length > 1) videoId = segments[1];
      }
    }

    if (videoId != null && !_youtubeId.hasMatch(videoId)) {
      videoId = null;
    }

    final playlistId = uri.queryParameters['list'];
    final startAt = _parseTime(
      uri.queryParameters['t'] ??
          uri.queryParameters['start'] ??
          uri.queryParameters['time_continue'],
    );

    if (videoId == null && playlistId == null) {
      throw const FormatException(
        'I could not find a video or playlist in that YouTube link.',
      );
    }

    final canonical = Uri(
      scheme: 'https',
      host: music ? 'music.youtube.com' : 'www.youtube.com',
      path: videoId == null ? '/playlist' : '/watch',
      queryParameters: {
        'v': ?videoId,
        'list': ?playlistId,
        if (startAt != null) 't': '${startAt.inSeconds}s',
      },
    );

    return MediaLink(
      raw: raw,
      uri: canonical,
      source: music ? MediaSource.youtubeMusic : MediaSource.youtube,
      videoId: videoId,
      playlistId: playlistId,
      startAt: startAt,
    );
  }

  static String? _vimeoId(Uri uri) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return null;
    final last = segments.last;
    if (RegExp(r'^\d+$').hasMatch(last)) return last;
    if (segments.length >= 2 && segments.first == 'video') return segments[1];
    return null;
  }

  /// `90`, `90s`, `1m30s`, `1h2m3s`, `1:30` or `1:02:03` → [Duration].
  static Duration? _parseTime(String? value) {
    if (value == null) return null;
    final text = value.trim().toLowerCase();
    if (text.isEmpty) return null;

    if (text.contains(':')) {
      final parts = text.split(':').map(int.tryParse).toList();
      if (parts.any((p) => p == null || p < 0)) return null;
      return switch (parts.length) {
        2 => Duration(minutes: parts[0]!, seconds: parts[1]!),
        3 => Duration(hours: parts[0]!, minutes: parts[1]!, seconds: parts[2]!),
        _ => null,
      };
    }

    final match = RegExp(r'^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s?)?$')
        .firstMatch(text);
    if (match == null) return null;
    final hours = int.tryParse(match.group(1) ?? '') ?? 0;
    final minutes = int.tryParse(match.group(2) ?? '') ?? 0;
    final seconds = int.tryParse(match.group(3) ?? '') ?? 0;
    if (hours == 0 && minutes == 0 && seconds == 0) return null;
    return Duration(hours: hours, minutes: minutes, seconds: seconds);
  }

  static Uri _https(Uri uri) {
    if (uri.scheme == 'https') return uri;
    return uri.replace(scheme: 'https');
  }
}
