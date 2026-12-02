import 'dart:io';

import '../models/media_item.dart';

/// A snapshot of how much space the library's media files occupy.
class StorageUsage {
  const StorageUsage({
    required this.totalBytes,
    required this.fileCount,
    required this.missingCount,
  });

  final int totalBytes;
  final int fileCount;
  final int missingCount;

  bool get isEmpty => fileCount == 0;
}

/// Sums the on-disk size of every library item. Items whose file has vanished
/// are counted as missing rather than throwing.
StorageUsage measureLibraryUsage(Iterable<MediaItem> items) {
  var total = 0;
  var files = 0;
  var missing = 0;

  for (final item in items) {
    final path = item.localPath;
    if (path.isEmpty) {
      missing++;
      continue;
    }
    final file = File(path);
    if (!file.existsSync()) {
      missing++;
      continue;
    }
    files++;
    try {
      total += file.lengthSync();
    } catch (_) {
      total += item.sizeBytes ?? 0;
    }
  }

  return StorageUsage(
    totalBytes: total,
    fileCount: files,
    missingCount: missing,
  );
}

/// Items that auto-clean may remove: created before [cutoff], optionally
/// sparing favorites.
List<MediaItem> autoCleanCandidates(
  Iterable<MediaItem> items, {
  required DateTime cutoff,
  required bool keepFavorites,
}) {
  return items
      .where(
        (item) =>
            item.createdAt.isBefore(cutoff) &&
            !(keepFavorites && item.isFavorite),
      )
      .toList();
}

/// Human labels for the auto-clean choices.
const Map<int, String> autoCleanLabels = <int, String>{
  0: 'Off',
  7: 'After 7 days',
  30: 'After 30 days',
  90: 'After 90 days',
};
