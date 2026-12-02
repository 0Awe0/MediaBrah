import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/models/playlist.dart';
import 'package:mediabrah/core/playlists/playlist_transfer.dart';

void main() {
  final createdAt = DateTime(2026, 1, 1);
  final playlist = Playlist(
    id: 'p1',
    name: 'Road trip',
    createdAt: createdAt,
    itemIds: const ['a', 'b'],
  );
  final items = [
    MediaItem(
      id: 'a',
      title: 'Highway Song',
      localPath: r'C:\Music\highway.mp3',
      kind: MediaKind.audio,
      format: 'mp3',
      createdAt: createdAt,
      durationSeconds: 210,
    ),
    MediaItem(
      id: 'b',
      title: 'Sunset Clip',
      localPath: r'C:\Videos\sunset.mp4',
      kind: MediaKind.video,
      format: 'mp4',
      createdAt: createdAt,
      sourceUrl: 'https://example.com/watch?v=1',
    ),
  ];

  test('JSON round-trips name and entries', () {
    final decoded = PlaylistTransfer.fromJson(
      PlaylistTransfer.toJson(playlist, items),
    );

    expect(decoded.name, 'Road trip');
    expect(decoded.entries, hasLength(2));
    expect(decoded.entries.first.title, 'Highway Song');
    expect(decoded.entries.first.path, r'C:\Music\highway.mp3');
    expect(decoded.entries.last.sourceUrl, 'https://example.com/watch?v=1');
  });

  test('M3U round-trips titles, durations and paths', () {
    final decoded = PlaylistTransfer.fromM3u(
      PlaylistTransfer.toM3u(playlist, items),
    );

    expect(decoded.name, 'Road trip');
    expect(decoded.entries, hasLength(2));
    expect(decoded.entries.first.durationSeconds, 210);
    expect(decoded.entries.first.title, 'Highway Song');
    expect(decoded.entries.first.path, r'C:\Music\highway.mp3');
  });

  test('decode sniffs JSON and M3U', () {
    expect(
      PlaylistTransfer.decode(PlaylistTransfer.toJson(playlist, items)).name,
      'Road trip',
    );
    expect(
      PlaylistTransfer.decode(PlaylistTransfer.toM3u(playlist, items)).name,
      'Road trip',
    );
  });

  test('bare JSON list and URL-only entries are accepted', () {
    final decoded = PlaylistTransfer.decode(
      '[{"title":"One","path":"https://example.com/one"}]',
    );

    expect(decoded.name, 'Imported mixtape');
    expect(decoded.entries.single.title, 'One');
    expect(decoded.entries.single.path, 'https://example.com/one');
  });
}
