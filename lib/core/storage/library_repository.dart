import '../models/media_item.dart';

/// Abstract storage for the media library. UI depends on this interface so the
/// JSON implementation can later be swapped for Drift without rework.
abstract class LibraryRepository {
  Future<List<MediaItem>> loadAll();
  List<MediaItem> loadAllSync();
  Future<void> saveAll(List<MediaItem> items);

  Future<MediaItem?> findById(String id);
  Future<void> upsert(MediaItem item);
  Future<bool> update(String id, MediaItem Function(MediaItem) transform);
  Future<void> delete(String id);

  Future<void> setFavorite(String id, bool value);
  Future<void> setPrivate(String id, bool value);
  Future<void> updateProgress(String id, int positionSeconds);
  Future<void> markPlayed(String id);
}
