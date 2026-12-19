import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:file_selector/file_selector.dart';

import '../../core/models/media_item.dart';
import '../../core/models/playlist.dart';
import '../../core/playlists/playlist_transfer.dart';
import '../../core/playlists/playlist_cover_store.dart';
import '../../core/storage/playlist_repository.dart';

final playlistRepositoryProvider = Provider<PlaylistRepository>((ref) {
  return JsonPlaylistRepository();
});

final playlistCoverStoreProvider = Provider((ref) => PlaylistCoverStore());

class PlaylistState {
  const PlaylistState({
    this.playlists = const <Playlist>[],
    this.loading = false,
  });

  final List<Playlist> playlists;
  final bool loading;

  PlaylistState copyWith({List<Playlist>? playlists, bool? loading}) {
    return PlaylistState(
      playlists: playlists ?? this.playlists,
      loading: loading ?? this.loading,
    );
  }
}

class PlaylistNotifier extends Notifier<PlaylistState> {
  @override
  PlaylistState build() {
    final repo = ref.read(playlistRepositoryProvider);
    final items = repo.loadAllSync();
    return PlaylistState(playlists: items, loading: false);
  }

  Future<void> refresh() async {
    final repo = ref.read(playlistRepositoryProvider);
    final items = await repo.loadAll();
    state = state.copyWith(playlists: items, loading: false);
  }

  Future<Playlist> create(
    String name, {
    String? description,
    Iterable<String> itemIds = const [],
  }) async {
    final repo = ref.read(playlistRepositoryProvider);
    final playlist = Playlist(
      id: const Uuid().v4(),
      name: name,
      description: description,
      itemIds: List.unmodifiable(itemIds.toSet()),
      createdAt: DateTime.now(),
    );
    try {
      await repo.upsert(playlist);
      await refresh();
    } catch (e) {
      // Re-throw with context for UI error handling
      throw Exception('Failed to save playlist: $e');
    }
    return playlist;
  }

  Future<void> rename(String id, String name) async {
    final repo = ref.read(playlistRepositoryProvider);
    final existing = state.playlists.firstWhere((p) => p.id == id);
    await repo.upsert(existing.copyWith(name: name, updatedAt: DateTime.now()));
    await refresh();
  }

  /// Clears saved mixtapes without touching the media library or its files.
  Future<void> clearAll() async {
    final repo = ref.read(playlistRepositoryProvider);
    await repo.saveAll(const <Playlist>[]);
    if (!ref.mounted) return;
    state = state.copyWith(playlists: const <Playlist>[], loading: false);
  }

  Future<void> delete(String id) async {
    final repo = ref.read(playlistRepositoryProvider);
    final cover = state.playlists.firstWhere((p) => p.id == id).coverPath;
    await repo.delete(id);
    await refresh();
    await ref.read(playlistCoverStoreProvider).removeOwned(cover);
  }

  Future<void> setCover(String id, XFile? source) async {
    final store = ref.read(playlistCoverStoreProvider);
    final path = source == null ? null : await store.importImage(source);
    String? oldPath;
    try {
      // Re-read after the picker/import so other edits are preserved.
      final existing = state.playlists.firstWhere((p) => p.id == id);
      oldPath = existing.coverPath;
      await ref
          .read(playlistRepositoryProvider)
          .upsert(
            existing.copyWith(
              coverPath: path,
              clearCover: path == null,
              updatedAt: DateTime.now(),
            ),
          );
    } catch (_) {
      await store.removeOwned(path);
      rethrow;
    }
    await refresh();
    await store.removeOwned(oldPath);
  }

  Future<void> addItems(String playlistId, List<String> itemIds) async {
    final repo = ref.read(playlistRepositoryProvider);
    final existing = state.playlists.firstWhere((p) => p.id == playlistId);
    final merged = <String>{...existing.itemIds, ...itemIds}.toList();
    await repo.upsert(
      existing.copyWith(itemIds: merged, updatedAt: DateTime.now()),
    );
    await refresh();
  }

  Future<void> removeItem(String playlistId, String itemId) async {
    final repo = ref.read(playlistRepositoryProvider);
    final existing = state.playlists.firstWhere((p) => p.id == playlistId);
    final updated = existing.itemIds.where((e) => e != itemId).toList();
    await repo.upsert(
      existing.copyWith(itemIds: updated, updatedAt: DateTime.now()),
    );
    await refresh();
  }

  /// Reorders [visibleIds] while keeping hidden or unresolved IDs in their
  /// existing slots. The screen passes only entries it can resolve, so its
  /// indices must not be applied directly to the stored list.
  Future<void> reorder(
    String playlistId,
    int oldIndex,
    int newIndex, {
    List<String>? visibleIds,
  }) async {
    final repo = ref.read(playlistRepositoryProvider);
    final existing = state.playlists.firstWhere((p) => p.id == playlistId);
    final items = List<String>.from(existing.itemIds);
    if (visibleIds == null) {
      if (oldIndex < 0 || oldIndex >= items.length) return;
      final clampedNew = newIndex.clamp(0, items.length - 1);
      final moved = items.removeAt(oldIndex);
      items.insert(clampedNew, moved);
    } else {
      final visible = visibleIds.toSet();
      final ordered = items.where(visible.contains).toList();
      if (oldIndex < 0 || oldIndex >= ordered.length) return;
      final clampedNew = newIndex.clamp(0, ordered.length - 1);
      final moved = ordered.removeAt(oldIndex);
      ordered.insert(clampedNew, moved);
      var nextVisible = 0;
      for (var i = 0; i < items.length; i++) {
        if (visible.contains(items[i])) {
          items[i] = ordered[nextVisible++];
        }
      }
    }
    await repo.upsert(
      existing.copyWith(itemIds: items, updatedAt: DateTime.now()),
    );
    await refresh();
  }

  /// Creates a playlist from imported entries, matching each entry to a
  /// library item by local path, source URL or title.
  Future<Playlist> importPlaylist(
    ImportedPlaylist imported,
    List<MediaItem> library,
  ) async {
    final matchedIds = <String>[];
    for (final entry in imported.entries) {
      final match = _matchEntry(entry, library);
      if (match != null && !matchedIds.contains(match.id)) {
        matchedIds.add(match.id);
      }
    }
    final repo = ref.read(playlistRepositoryProvider);
    final playlist = Playlist(
      id: const Uuid().v4(),
      name: imported.name.trim().isEmpty
          ? 'Imported mixtape'
          : imported.name.trim(),
      description: imported.description,
      itemIds: matchedIds,
      createdAt: DateTime.now(),
    );
    await repo.upsert(playlist);
    await refresh();
    return playlist;
  }

  MediaItem? _matchEntry(ImportedPlaylistEntry entry, List<MediaItem> library) {
    final path = entry.path;
    if (path != null && path.isNotEmpty) {
      for (final item in library) {
        if (item.localPath == path) return item;
      }
    }
    final url = entry.sourceUrl;
    if (url != null && url.isNotEmpty) {
      for (final item in library) {
        if (item.sourceUrl == url) return item;
      }
      // An M3U may contain the original URL as the path.
      for (final item in library) {
        if (item.sourceUrl == path) return item;
      }
    }
    for (final item in library) {
      if (item.title.toLowerCase() == entry.title.toLowerCase()) return item;
    }
    return null;
  }

  /// Resolves a playlist's items against the library.
  List<MediaItem> resolveItems(Playlist playlist, List<MediaItem> library) {
    final byId = {for (final m in library) m.id: m};
    return playlist.itemIds
        .map((id) => byId[id])
        .whereType<MediaItem>()
        .toList();
  }

  /// Smart playlist: recently added (last 20 by createdAt).
  List<MediaItem> recentlyAdded(List<MediaItem> library) =>
      (List<MediaItem>.from(
        library,
      )..sort((a, b) => b.createdAt.compareTo(a.createdAt))).take(20).toList();

  /// Smart playlist: most played.
  List<MediaItem> mostPlayed(List<MediaItem> library) => (List<MediaItem>.from(
    library,
  )..sort((a, b) => b.playCount.compareTo(a.playCount))).take(20).toList();

  /// Smart playlist: favorites.
  List<MediaItem> favorites(List<MediaItem> library) =>
      library.where((e) => e.isFavorite).toList();
}

final playlistProvider = NotifierProvider<PlaylistNotifier, PlaylistState>(
  PlaylistNotifier.new,
);
