import 'package:material_ui/material_ui.dart';

import '../util/formatters.dart';

/// One downloadable stream as reported by the engine. YouTube splits audio and
/// video, so most videos expose several video-only and audio-only formats.
@immutable
class MediaFormat {
  const MediaFormat({
    required this.formatId,
    required this.ext,
    this.videoCodec,
    this.audioCodec,
    this.width,
    this.height,
    this.fps,
    this.bitrate,
    this.audioBitrate,
    this.sampleRate,
    this.filesize,
    this.note,
  });

  factory MediaFormat.fromJson(Map<String, dynamic> json) {
    // HTML embeds and X often omit codecs for MP4s and HLS audio tracks.
    // Like yt-dlp, distinguish an unknown codec from explicit "none".
    final ext = _string(json['ext']);
    final videoContainer = const {
      'mp4',
      'webm',
      'mkv',
      'mov',
      'm4v',
      'ogv',
    }.contains(ext);
    final unknown = videoContainer && json['url'] != null ? 'unknown' : null;
    return MediaFormat(
      formatId: _string(json['format_id']) ?? 'unknown',
      ext: ext ?? 'mp4',
      videoCodec: _string(json['vcodec']) ?? unknown,
      audioCodec: _string(json['acodec']) ?? unknown,
      width: _int(json['width']),
      height: _int(json['height']),
      fps: _double(json['fps']),
      bitrate: _double(json['tbr']),
      audioBitrate: _double(json['abr']),
      sampleRate: _double(json['asr']),
      filesize: _int(json['filesize']) ?? _int(json['filesize_approx']),
      note: _string(json['format_note']),
    );
  }

  final String formatId;
  final String ext;

  /// `null` or `'none'` when the stream has no video.
  final String? videoCodec;

  /// `null` or `'none'` when the stream has no audio.
  final String? audioCodec;

  final int? width;
  final int? height;
  final double? fps;

  /// The shorter side of the video, including for portrait sources.
  int? get resolution {
    final w = width;
    final h = height;
    if (h == null || h <= 0) return w != null && w > 0 ? w : null;
    return w != null && w > 0 && w < h ? w : h;
  }

  /// Total bitrate in kbps.
  final double? bitrate;
  final double? audioBitrate;
  final double? sampleRate;
  final int? filesize;
  final String? note;

  bool get hasVideo => videoCodec != null && videoCodec != 'none';
  bool get hasAudio => audioCodec != null && audioCodec != 'none';
  bool get isAudioOnly => hasAudio && !hasVideo;

  /// `1080p60` for video, `160 kbps` for audio, or the engine's own note.
  String get qualityLabel {
    if (hasVideo) {
      return formatQuality(height: height, fps: fps, bitrate: bitrate);
    }
    return formatQuality(bitrate: audioBitrate ?? bitrate);
  }

  String get sizeLabel => formatBytes(filesize);

  @override
  String toString() => 'MediaFormat($formatId, $ext, $qualityLabel)';
}

/// Everything the downloader needs to know about a link before downloading it.
/// Built from `yt-dlp --dump-single-json`; playlists keep their entries.
@immutable
class MediaMetadata {
  const MediaMetadata({
    required this.id,
    required this.title,
    this.uploader,
    this.channel,
    this.description,
    this.thumbnailUrl,
    this.webpageUrl,
    this.playlistIndex,
    this.duration,
    this.isLive = false,
    this.viewCount,
    this.formats = const [],
    this.downloadUnavailableReason,
    this.subtitleLanguages = const {},
    this.automaticCaptionLanguages = const {},
    this.entries = const [],
  });

  factory MediaMetadata.fromJson(
    Map<String, dynamic> json, {
    Uri? fallbackUrl,
  }) {
    final entriesJson = json['entries'];
    final entries = <MediaMetadata>[];
    if (entriesJson is List) {
      for (final entry in entriesJson) {
        if (entry is Map) {
          entries.add(
            MediaMetadata.fromJson(
              entry.cast<String, dynamic>(),
              fallbackUrl: fallbackUrl,
            ),
          );
        }
      }
    }

    final formatsJson = json['formats'];
    final formats = <MediaFormat>[];
    if (formatsJson is List) {
      for (final format in formatsJson) {
        if (format is Map) {
          formats.add(MediaFormat.fromJson(format.cast<String, dynamic>()));
        }
      }
    }

    final webpageUrlText = _string(json['webpage_url']);
    final webpageUrl =
        (webpageUrlText == null ? null : Uri.tryParse(webpageUrlText)) ??
        fallbackUrl;

    return MediaMetadata(
      id: _string(json['id']) ?? _idFromUrl(webpageUrl) ?? 'unknown',
      title: _string(json['title']) ?? 'Untitled tape',
      uploader: _string(json['uploader']),
      channel: _string(json['channel']) ?? _string(json['uploader']),
      description: _string(json['description']),
      thumbnailUrl: _string(json['thumbnail']) ?? _lastThumbnail(json),
      webpageUrl: webpageUrl,
      playlistIndex: _int(json['playlist_index']),
      duration: _duration(json['duration']),
      isLive: json['is_live'] == true || json['live_status'] == 'is_live',
      viewCount: _int(json['view_count']),
      formats: formats,
      subtitleLanguages: _captionLanguages(json['subtitles']),
      automaticCaptionLanguages: _captionLanguages(json['automatic_captions']),
      entries: entries,
    );
  }

  final String id;
  final String title;
  final String? uploader;
  final String? channel;
  final String? description;
  final String? thumbnailUrl;
  final Uri? webpageUrl;
  final int? playlistIndex;
  final Duration? duration;
  final bool isLive;
  final int? viewCount;
  final List<MediaFormat> formats;

  /// The source was identified, but the engine could not find usable streams.
  final String? downloadUnavailableReason;

  /// Languages with human-made subtitles, keyed by ISO code.
  final Set<String> subtitleLanguages;

  /// Languages with auto-generated captions, keyed by ISO code.
  final Set<String> automaticCaptionLanguages;

  /// Non-empty when the link points at a playlist.
  final List<MediaMetadata> entries;

  bool get isPlaylist => entries.isNotEmpty;

  String get channelLabel => channel ?? uploader ?? 'Unknown channel';

  /// Video streams sorted best-first, deduplicated by resolution and codec.
  List<MediaFormat> get videoFormats {
    final seen = <String>{};
    final result =
        formats
            .where((format) => format.hasVideo)
            .where(
              (format) => seen.add(
                '${format.height}-${format.ext}-${format.videoCodec ?? ''}',
              ),
            )
            .toList()
          ..sort((a, b) => (b.height ?? 0).compareTo(a.height ?? 0));
    return result;
  }

  /// Audio-only streams sorted by bitrate, best first.
  List<MediaFormat> get audioFormats {
    final result = formats.where((format) => format.isAudioOnly).toList()
      ..sort((a, b) => (b.audioBitrate ?? 0).compareTo(a.audioBitrate ?? 0));
    return result;
  }

  @override
  String toString() => 'MediaMetadata($id, $title)';
}

String? _string(Object? value) {
  if (value is String && value.trim().isNotEmpty) return value.trim();
  return null;
}

int? _int(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

double? _double(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

Duration? _duration(Object? value) {
  final seconds = _double(value);
  if (seconds == null || seconds <= 0) return null;
  return Duration(milliseconds: (seconds * 1000).round());
}

String? _lastThumbnail(Map<String, dynamic> json) {
  final thumbnails = json['thumbnails'];
  if (thumbnails is! List || thumbnails.isEmpty) return null;
  final last = thumbnails.last;
  if (last is Map) return _string(last['url']);
  return null;
}

Set<String> _captionLanguages(Object? value) {
  if (value is! Map) return const {};
  return value.keys.whereType<String>().toSet();
}

String? _idFromUrl(Uri? url) {
  if (url == null) return null;
  final fromQuery = url.queryParameters['v'];
  if (fromQuery != null && fromQuery.trim().isNotEmpty) return fromQuery;
  final segments = url.pathSegments
      .where((segment) => segment.isNotEmpty)
      .toList();
  final host = url.host.toLowerCase();
  if ((host == 'youtu.be' || host.endsWith('.youtu.be')) &&
      segments.isNotEmpty) {
    return segments.first;
  }
  if (segments.length >= 2 &&
      const {'shorts', 'live', 'embed'}.contains(segments.first)) {
    return segments[1];
  }
  return null;
}
