import 'audio_tags.dart';

/// A single piece of media stored in the MediaBrah library.
///
/// Pure-Dart model (no DB dependency) so it can be serialised to JSON and
/// later swapped for a Drift row without touching the UI.
class MediaItem {
  const MediaItem({
    required this.id,
    required this._title,
    required this.localPath,
    required this.kind,
    required this.format,
    required this.createdAt,
    this.sourceUrl,
    this.durationSeconds,
    this.sizeBytes,
    this.thumbnailPath,
    this.thumbnailUrl,
    this.channel,
    this.audioTags,
    this.lastPlayedAt,
    this.positionSeconds = 0,
    this.playCount = 0,
    this.isFavorite = false,
    this.isPrivate = false,
  });

  final String id;
  final String _title;
  String get title {
    final tagged = audioTags?.title;
    return tagged == null || tagged.trim().isEmpty ? _title : tagged;
  }

  final String localPath;
  final MediaKind kind;
  final String format;
  final DateTime createdAt;
  final String? sourceUrl;
  final int? durationSeconds;
  final int? sizeBytes;
  final String? thumbnailPath;
  final String? thumbnailUrl;
  final String? channel;
  final AudioTags? audioTags;

  bool get isMp3 => kind == MediaKind.audio && format.toLowerCase() == 'mp3';
  String? get artistLabel {
    for (final value in [audioTags?.artist, audioTags?.albumArtist, channel]) {
      if (value != null && value.trim().isNotEmpty) return value;
    }
    return null;
  }

  /// Matches a lowercase search query against the searchable library fields.
  bool matchesSearch(String query) => [
    title,
    channel,
    artistLabel,
    audioTags?.albumArtist,
    audioTags?.album,
    audioTags?.genre,
    audioTags?.year?.toString(),
    format,
  ].whereType<String>().any((value) => value.toLowerCase().contains(query));

  final DateTime? lastPlayedAt;
  final int positionSeconds;
  final int playCount;
  final bool isFavorite;

  /// When true the tape only appears after the private vault is unlocked.
  final bool isPrivate;

  MediaItem copyWith({
    String? title,
    String? localPath,
    MediaKind? kind,
    String? format,
    DateTime? createdAt,
    String? sourceUrl,
    int? durationSeconds,
    int? sizeBytes,
    String? thumbnailPath,
    String? thumbnailUrl,
    String? channel,
    AudioTags? audioTags,
    bool clearAudioTags = false,
    DateTime? lastPlayedAt,
    int? positionSeconds,
    int? playCount,
    bool? isFavorite,
    bool? isPrivate,
  }) {
    return MediaItem(
      id: id,
      title: title ?? _title,
      localPath: localPath ?? this.localPath,
      kind: kind ?? this.kind,
      format: format ?? this.format,
      createdAt: createdAt ?? this.createdAt,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      channel: channel ?? this.channel,
      audioTags: clearAudioTags ? null : (audioTags ?? this.audioTags),
      lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
      positionSeconds: positionSeconds ?? this.positionSeconds,
      playCount: playCount ?? this.playCount,
      isFavorite: isFavorite ?? this.isFavorite,
      isPrivate: isPrivate ?? this.isPrivate,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': _title,
    'localPath': localPath,
    'kind': kind.name,
    'format': format,
    'createdAt': createdAt.toIso8601String(),
    'sourceUrl': sourceUrl,
    'durationSeconds': durationSeconds,
    'sizeBytes': sizeBytes,
    'thumbnailPath': thumbnailPath,
    'thumbnailUrl': thumbnailUrl,
    'channel': channel,
    if (audioTags != null) 'audioTags': audioTags!.toJson(),
    'lastPlayedAt': lastPlayedAt?.toIso8601String(),
    'positionSeconds': positionSeconds,
    'playCount': playCount,
    'isFavorite': isFavorite,
    'isPrivate': isPrivate,
  };

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    return MediaItem(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Untitled tape',
      localPath: json['localPath'] as String? ?? '',
      kind: MediaKind.values.firstWhere(
        (k) => k.name == json['kind'],
        orElse: () => MediaKind.video,
      ),
      format: json['format'] as String? ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      sourceUrl: json['sourceUrl'] as String?,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
      thumbnailPath: json['thumbnailPath'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      channel: json['channel'] as String?,
      audioTags: switch (json['audioTags']) {
        final Map<Object?, Object?> tags => AudioTags.fromMap(tags),
        _ => null,
      },
      lastPlayedAt: DateTime.tryParse(json['lastPlayedAt'] as String? ?? ''),
      positionSeconds: (json['positionSeconds'] as num?)?.toInt() ?? 0,
      playCount: (json['playCount'] as num?)?.toInt() ?? 0,
      isFavorite: json['isFavorite'] as bool? ?? false,
      isPrivate: json['isPrivate'] as bool? ?? false,
    );
  }
}

enum MediaKind { video, audio }

enum LibrarySort { date, name, size, duration }

enum LibraryFilter { all, video, audio }
