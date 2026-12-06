/// Embedded song information, separate from the download title and channel.
class AudioTags {
  const AudioTags({
    this.title,
    this.artist,
    this.albumArtist,
    this.album,
    this.year,
    this.genre,
    this.track,
    this.disc,
    this.composer,
    this.lyrics,
  });

  final String? title;
  final String? artist;
  final String? albumArtist;
  final String? album;
  final int? year;
  final String? genre;
  final String? track;
  final String? disc;
  final String? composer;
  final String? lyrics;

  factory AudioTags.fromMap(Map<Object?, Object?> source) {
    final tags = <String, String>{
      for (final MapEntry(:key, :value) in source.entries)
        if (key is String && (value is String || value is int))
          key.toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_'): value
              .toString()
              .split('\u0000')
              .map((part) => part.trim())
              .where((part) => part.isNotEmpty)
              .join('; '),
    };
    String? text(String key) {
      final value = tags[key];
      return value == null || value.isEmpty ? null : value;
    }

    int? yearOf(String key) {
      final value = RegExp(r'^\d{4}(?!\d)').stringMatch(text(key) ?? '');
      final year = int.tryParse(value ?? '');
      return year != null && year > 0 ? year : null;
    }

    final lyrics =
        text('lyrics') ??
        text('unsyncedlyrics') ??
        tags.entries
            .where((entry) => entry.key.startsWith('lyrics_'))
            .map((entry) => entry.value)
            .firstOrNull;
    return AudioTags(
      title: text('title'),
      artist: text('artist') ?? text('performer'),
      albumArtist: text('album_artist') ?? text('albumartist'),
      album: text('album'),
      year: yearOf('date') ?? yearOf('year'),
      genre: text('genre'),
      track: text('track'),
      disc: text('disc'),
      composer: text('composer'),
      lyrics: lyrics != null && lyrics.length <= 128 * 1024 ? lyrics : null,
    );
  }

  Map<String, Object?> toJson() => {
    'title': title,
    'artist': artist,
    'album_artist': albumArtist,
    'album': album,
    'year': year,
    'genre': genre,
    'track': track,
    'disc': disc,
    'composer': composer,
    if (lyrics != null) 'lyrics': lyrics,
  };

  bool get isEmpty => this == const AudioTags();

  Object get _fields => (
    title,
    artist,
    albumArtist,
    album,
    year,
    genre,
    track,
    disc,
    composer,
    lyrics,
  );

  @override
  bool operator ==(Object other) =>
      other is AudioTags && _fields == other._fields;

  @override
  int get hashCode => _fields.hashCode;
}
