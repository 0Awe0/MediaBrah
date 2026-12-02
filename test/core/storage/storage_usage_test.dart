import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/storage/storage_usage.dart';

MediaItem item({
  required String id,
  required String path,
  required DateTime createdAt,
  bool favorite = false,
}) {
  return MediaItem(
    id: id,
    title: id,
    localPath: path,
    kind: MediaKind.video,
    format: 'mp4',
    createdAt: createdAt,
    isFavorite: favorite,
  );
}

void main() {
  group('measureLibraryUsage', () {
    test('sums real file sizes and counts missing files', () async {
      final dir = await Directory.systemTemp.createTemp('mediabrah_usage');
      addTearDown(() => dir.delete(recursive: true));

      final present = File('${dir.path}/one.mp4');
      await present.writeAsBytes(List.filled(1024, 0));

      final usage = measureLibraryUsage([
        item(id: 'one', path: present.path, createdAt: DateTime.now()),
        item(
          id: 'missing',
          path: '${dir.path}/gone.mp4',
          createdAt: DateTime.now(),
        ),
      ]);

      expect(usage.totalBytes, 1024);
      expect(usage.fileCount, 1);
      expect(usage.missingCount, 1);
    });
  });

  group('autoCleanCandidates', () {
    final now = DateTime(2026, 6, 1);

    test('returns tapes older than the cutoff', () {
      final old = now.subtract(const Duration(days: 40));
      final fresh = now.subtract(const Duration(days: 2));

      final result = autoCleanCandidates(
        [
          item(id: 'old', path: 'a', createdAt: old),
          item(id: 'fresh', path: 'b', createdAt: fresh),
        ],
        cutoff: now.subtract(const Duration(days: 30)),
        keepFavorites: false,
      );

      expect(result.map((e) => e.id), ['old']);
    });

    test('spares favorites when asked', () {
      final old = now.subtract(const Duration(days: 40));

      final result = autoCleanCandidates(
        [item(id: 'loved', path: 'a', createdAt: old, favorite: true)],
        cutoff: now.subtract(const Duration(days: 30)),
        keepFavorites: true,
      );

      expect(result, isEmpty);
    });
  });
}
