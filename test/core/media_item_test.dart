import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/models/audio_tags.dart';
import 'package:mediabrah/core/models/media_item.dart';

void main() {
  test('blank tag values fall back to the original title and artist', () {
    final item = MediaItem(
      id: 'tape',
      title: 'Original title',
      localPath: '/music/tape.mp3',
      kind: MediaKind.audio,
      format: 'mp3',
      createdAt: DateTime(2026),
      channel: 'Uploader',
      audioTags: const AudioTags(title: '  ', artist: '', albumArtist: '\t'),
    );

    expect(item.title, 'Original title');
    expect(item.artistLabel, 'Uploader');
  });

  test('tagged title and artist still take precedence', () {
    final item = MediaItem(
      id: 'tape',
      title: 'Uploader - Song',
      localPath: '/music/tape.mp3',
      kind: MediaKind.audio,
      format: 'mp3',
      createdAt: DateTime(2026),
      channel: 'Uploader',
      audioTags: const AudioTags(title: 'Song', artist: 'Band'),
    );

    expect(item.title, 'Song');
    expect(item.artistLabel, 'Band');
  });
}
