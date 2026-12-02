import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/features/library/library_provider.dart';

MediaItem item(String id, {String? channel, MediaKind kind = MediaKind.video}) {
  return MediaItem(
    id: id,
    title: id,
    localPath: '/tmp/$id.mp4',
    kind: kind,
    format: 'mp4',
    createdAt: DateTime(2026),
    channel: channel,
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
}
