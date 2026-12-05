import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/features/library/library_provider.dart';

MediaItem item(
  String id, {
  String? channel,
  MediaKind kind = MediaKind.video,
  String format = 'mp4',
  bool isPrivate = false,
  bool isFavorite = false,
  DateTime? lastPlayedAt,
}) {
  return MediaItem(
    id: id,
    title: id,
    localPath: '/tmp/$id.$format',
    kind: kind,
    format: format,
    createdAt: DateTime(2026),
    channel: channel,
    isPrivate: isPrivate,
    isFavorite: isFavorite,
    lastPlayedAt: lastPlayedAt,
  );
}

void main() {
  final items = [
    item('one', channel: 'Alpha'),
    item('two', channel: 'Beta', kind: MediaKind.audio),
    item('three', channel: 'Alpha'),
  ];

  test('visible filters by channel and kind', () {
    const state = LibraryState();
    final byChannel = state.copyWith(items: items, channel: 'Alpha').visible;
    expect(byChannel.map((e) => e.id), ['one', 'three']);

    final audio = state
        .copyWith(items: items, filter: LibraryFilter.audio)
        .visible;
    expect(audio.map((e) => e.id), ['two']);
  });

  test('visible searches title and channel', () {
    const state = LibraryState();
    expect(
      state.copyWith(items: items, query: 'beta').visible.map((e) => e.id),
      ['two'],
    );
    expect(
      state.copyWith(items: items, query: 'alpha').visible.map((e) => e.id),
      ['one', 'three'],
    );
  });

  test('clearChannel resets the filter', () {
    final filtered = const LibraryState().copyWith(channel: 'Alpha');
    expect(filtered.channel, 'Alpha');
    expect(filtered.copyWith(clearChannel: true).channel, isNull);
  });

  test('visible filters by file format', () {
    final mixed = [
      item('video'),
      item('song', kind: MediaKind.audio, format: 'mp3'),
      item('archive', kind: MediaKind.audio, format: 'flac'),
    ];
    final state = const LibraryState();
    expect(
      state.copyWith(items: mixed, format: 'mp3').visible.map((e) => e.id),
      ['song'],
    );
    expect(
      state.copyWith(items: mixed, format: 'MP4').visible.map((e) => e.id),
      ['video'],
    );
    expect(state.copyWith(items: mixed).formats, ['flac', 'mp3', 'mp4']);
    expect(
      state.copyWith(format: 'mp3').copyWith(clearFormat: true).format,
      isNull,
    );
  });

  test('private tapes stay hidden until the vault is unlocked', () {
    final mixed = [
      item('public', channel: 'Alpha'),
      item('secret', channel: 'Beta', format: 'mp3', isPrivate: true),
    ];
    final locked = const LibraryState().copyWith(items: mixed);

    expect(locked.visible.map((e) => e.id), ['public']);
    expect(locked.revealed.map((e) => e.id), ['public']);
    expect(locked.channels, ['Alpha']);
    expect(locked.formats, ['mp4']);
    expect(locked.vaultCount, 1);

    final unlocked = locked.copyWith(vaultUnlocked: true);
    expect(unlocked.visible.map((e) => e.id), ['public', 'secret']);
    expect(unlocked.revealed.map((e) => e.id), ['public', 'secret']);
    expect(unlocked.channels, ['Alpha', 'Beta']);
    expect(unlocked.formats, ['mp3', 'mp4']);
  });

  test('private tapes are filtered from favorites, history and selection', () {
    final mixed = [
      item('public', isFavorite: true, lastPlayedAt: DateTime(2026, 1, 1)),
      item(
        'secret',
        isPrivate: true,
        isFavorite: true,
        lastPlayedAt: DateTime(2026, 2, 1),
      ),
    ];
    final locked = const LibraryState().copyWith(
      items: mixed,
      selectedId: 'secret',
    );

    expect(locked.favorites.map((e) => e.id), ['public']);
    expect(locked.recentlyPlayed.map((e) => e.id), ['public']);
    expect(locked.selected, isNull);

    final unlocked = locked.copyWith(vaultUnlocked: true);
    expect(unlocked.favorites.map((e) => e.id).toSet(), {'public', 'secret'});
    expect(unlocked.recentlyPlayed.map((e) => e.id), ['secret', 'public']);
    expect(unlocked.selected?.id, 'secret');
  });
}
