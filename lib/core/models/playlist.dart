class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    this.description,
    this.coverPath,
    this.itemIds = const <String>[],
    required this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String? description;
  final String? coverPath;
  final List<String> itemIds;
  final DateTime createdAt;
  final DateTime? updatedAt;

  Playlist copyWith({
    String? name,
    String? description,
    String? coverPath,
    bool clearCover = false,
    List<String>? itemIds,
    DateTime? updatedAt,
  }) {
    return Playlist(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      coverPath: clearCover ? null : (coverPath ?? this.coverPath),
      itemIds: itemIds ?? this.itemIds,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'description': description,
    'coverPath': coverPath,
    'itemIds': itemIds,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt?.toIso8601String(),
  };

  factory Playlist.fromJson(Map<String, dynamic> json) {
    return Playlist(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Untitled mixtape',
      description: json['description'] as String?,
      coverPath: json['coverPath'] as String?,
      itemIds: (json['itemIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
    );
  }
}

/// Smart playlist kinds that are derived rather than stored.
enum SmartPlaylistKind { recentlyAdded, mostPlayed, favorites }
