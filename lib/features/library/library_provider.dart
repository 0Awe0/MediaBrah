import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/engine/download_paths.dart';
import '../../core/engine/local_media_info.dart';
import '../../core/models/media_item.dart';
import '../../core/settings/app_preferences.dart';
import '../../core/storage/json_library_repository.dart';
import '../../core/storage/library_repository.dart';
import '../../core/storage/storage_usage.dart';

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  return JsonLibraryRepository();
});

class LibraryState {
  const LibraryState({
    this.items = const <MediaItem>[],
    this.loading = false,
    this.query = '',
    this.sort = LibrarySort.date,
    this.filter = LibraryFilter.all,
    this.viewMode = LibraryViewMode.grid,
    this.selectedTab = 0,
    this.channel,
  });

  final List<MediaItem> items;
  final bool loading;
  final String query;
  final LibrarySort sort;
  final LibraryFilter filter;
  final LibraryViewMode viewMode;
  final int selectedTab;
  final String? channel;

  LibraryState copyWith({
    List<MediaItem>? items,
    bool? loading,
    String? query,
    LibrarySort? sort,
    LibraryFilter? filter,
    LibraryViewMode? viewMode,
    int? selectedTab,
    String? channel,
    bool clearChannel = false,
  }) {
    return LibraryState(
      items: items ?? this.items,
      loading: loading ?? this.loading,
      query: query ?? this.query,
      sort: sort ?? this.sort,
      filter: filter ?? this.filter,
      viewMode: viewMode ?? this.viewMode,
      selectedTab: selectedTab ?? this.selectedTab,
      channel: clearChannel ? null : (channel ?? this.channel),
    );
  }

  List<MediaItem> get visible {
    var result = items.where((item) {
      if (channel != null && channel!.isNotEmpty && item.channel != channel) {
        return false;
      }
      if (filter == LibraryFilter.video && item.kind != MediaKind.video) {
        return false;
      }
      if (filter == LibraryFilter.audio && item.kind != MediaKind.audio) {
        return false;
      }
      if (query.trim().isEmpty) return true;
      final q = query.toLowerCase();
      return item.title.toLowerCase().contains(q) ||
          (item.channel?.toLowerCase().contains(q) ?? false) ||
          item.format.toLowerCase().contains(q);
    }).toList();

    result.sort((a, b) {
      switch (sort) {
        case LibrarySort.date:
          return b.createdAt.compareTo(a.createdAt);
        case LibrarySort.name:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        case LibrarySort.size:
          return (b.sizeBytes ?? 0).compareTo(a.sizeBytes ?? 0);
        case LibrarySort.duration:
          return (b.durationSeconds ?? 0).compareTo(a.durationSeconds ?? 0);
      }
    });
    return result;
  }

  List<MediaItem> get favorites =>
      items.where((e) => e.isFavorite).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<MediaItem> get recentlyPlayed =>
      (items.where((e) => e.lastPlayedAt != null).toList()
            ..sort((a, b) => b.lastPlayedAt!.compareTo(a.lastPlayedAt!)))
          .take(20)
          .toList();

  List<String> get channels =>
      (items.map((e) => e.channel).whereType<String>().toSet().toList()
        ..sort());
}

enum LibraryViewMode { grid, list }

class LibraryNotifier extends Notifier<LibraryState> {
  LibraryNotifier() : super();

  @override
  LibraryState build() {
    final repo = ref.read(libraryRepositoryProvider);
    final items = repo.loadAllSync();
    final cleaned = _sanitize(items);
    if (cleaned.length != items.length) {
      // Drop obviously invalid or duplicated entries so they stop showing up.
      unawaited(repo.saveAll(cleaned));
    }
    // If library is empty, schedule a post-frame auto-import from the downloads
    // folder. Doing it in build() would cause a circular dependency on the
    // library provider itself.
    if (cleaned.isEmpty) {
      unawaited(Future.microtask(() => _autoImportFromDownloads()));
    }
    return LibraryState(items: cleaned, loading: false);
  }

  Future<void> _autoImportFromDownloads() async {
    await scanAndImportDownloads();
    // State already updated via scanAndImportDownloads -> _load()
  }

  /// Removes entries that cannot be played and collapses duplicates so the
  /// library never grows stale junk like leftover test tapes.
  List<MediaItem> _sanitize(List<MediaItem> items) {
    final seen = <String, MediaItem>{};
    final cleaned = <MediaItem>[];
    for (final item in items) {
      final hasSource =
          item.localPath.trim().isNotEmpty ||
          (item.sourceUrl ?? '').trim().isNotEmpty;
      if (!hasSource) continue;
      if (item.title.trim().isEmpty) continue;
      final key = item.sourceUrl ?? item.localPath;
      if (key.isEmpty) continue;
      if (seen.containsKey(key)) continue;
      seen[key] = item;
      cleaned.add(item);
    }
    return cleaned;
  }

  Future<void> _load() async {
    try {
      final repo = ref.read(libraryRepositoryProvider);
      final items = await repo.loadAll();
      state = state.copyWith(items: items, loading: false);
    } catch (_) {
      state = state.copyWith(loading: false);
    }
  }

  Future<void> refresh() async {
    state = state.copyWith(loading: true);
    await _load();
  }

  Future<void> add(MediaItem item) async {
    final repo = ref.read(libraryRepositoryProvider);
    await repo.upsert(item);
    await _load();
  }

  Future<void> remove(String id) async {
    final repo = ref.read(libraryRepositoryProvider);
    await repo.delete(id);
    await _load();
  }

  Future<void> toggleFavorite(String id) async {
    final repo = ref.read(libraryRepositoryProvider);
    final item = state.items.firstWhere((e) => e.id == id);
    await repo.setFavorite(id, !item.isFavorite);
    await _load();
  }

  Future<void> updateProgress(String id, int positionSeconds) async {
    final repo = ref.read(libraryRepositoryProvider);
    await repo.updateProgress(id, positionSeconds);
    await _load();
  }

  Future<void> markPlayed(String id) async {
    final repo = ref.read(libraryRepositoryProvider);
    await repo.markPlayed(id);
    await _load();
  }

  /// Deletes media files and index entries created before the cutoff. Returns
  /// the number of tapes removed.
  Future<int> autoClean({required int days, bool keepFavorites = true}) async {
    if (days <= 0) return 0;
    final cutoff = DateTime.now().subtract(Duration(days: days));
    final candidates = autoCleanCandidates(
      state.items,
      cutoff: cutoff,
      keepFavorites: keepFavorites,
    );
    if (candidates.isEmpty) return 0;

    final repo = ref.read(libraryRepositoryProvider);
    for (final item in candidates) {
      _deleteIfPresent(item.localPath);
      if (item.thumbnailPath != null) {
        _deleteIfPresent(item.thumbnailPath!);
      }
      await repo.delete(item.id);
    }
    await _load();
    return candidates.length;
  }

  void _deleteIfPresent(String path) {
    if (path.isEmpty) return;
    try {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }

  void setQuery(String q) => state = state.copyWith(query: q);
  void setSort(LibrarySort s) => state = state.copyWith(sort: s);
  void setFilter(LibraryFilter f) => state = state.copyWith(filter: f);
  void setViewMode(LibraryViewMode m) => state = state.copyWith(viewMode: m);
  void setChannel(String? channel) => state = channel == null || channel.isEmpty
      ? state.copyWith(clearChannel: true)
      : state.copyWith(channel: channel);
  void setTab(int i) => state = state.copyWith(selectedTab: i);

  /// Scans the downloads folder for media files not yet in the library and
  /// imports them. Returns the number of new tapes added.
  ///
  /// Also repairs existing entries that are missing metadata (duration or
  /// thumbnail) so the library renders complete cards.
  Future<int> scanAndImportDownloads() async {
    final repo = ref.read(libraryRepositoryProvider);
    final prefs = AppPreferencesStore.read();
    final existingByPath = {
      for (final item in state.items) item.localPath: item,
    };

    // Collect all directories to scan: default + user-selected
    final dirsToScan = <String>[];
    final defaultDir = DownloadPaths.defaultDirectory;
    if (defaultDir != null) dirsToScan.add(defaultDir);
    if (prefs.downloadDirectory != null &&
        prefs.downloadDirectory != defaultDir) {
      dirsToScan.add(prefs.downloadDirectory!);
    }

    int added = 0;
    for (final downloadDir in dirsToScan) {
      final dir = Directory(downloadDir);
      if (!dir.existsSync()) continue;

      await for (final entity in dir.list(recursive: true)) {
        if (entity is! File) continue;
        final ext = entity.path.toLowerCase().split('.').last;
        if (!_isMediaExt(ext)) continue;

        final isAudio = _isAudioExt(ext);
        // Extract metadata (duration, thumbnail) from the file.
        final mediaInfo = await extractLocalMediaInfo(entity.path);

        final existing = existingByPath[entity.path];
        if (existing != null) {
          // Repair missing metadata on an existing entry.
          var changed = false;
          final duration = mediaInfo?.durationSeconds;
          final thumbnail = mediaInfo?.thumbnailPath;
          if (existing.durationSeconds == null && duration != null) {
            await repo.upsert(existing.copyWith(durationSeconds: duration));
            changed = true;
          }
          if (existing.thumbnailPath == null && thumbnail != null) {
            await repo.upsert(existing.copyWith(thumbnailPath: thumbnail));
            changed = true;
          }
          if (changed) {
            added++;
          }
          continue;
        }

        final item = MediaItem(
          id: Uuid().v4(),
          title: _prettyTitle(entity.path),
          localPath: entity.path,
          kind: isAudio ? MediaKind.audio : MediaKind.video,
          format: ext,
          createdAt: DateTime.fromMillisecondsSinceEpoch(
            entity.lastModifiedSync().millisecondsSinceEpoch,
          ),
          sizeBytes: entity.lengthSync(),
          durationSeconds: mediaInfo?.durationSeconds,
          thumbnailPath: mediaInfo?.thumbnailPath,
        );
        await repo.upsert(item);
        existingByPath[entity.path] = item;
        added++;
      }
    }
    if (added > 0) await _load();
    return added;
  }

  bool _isMediaExt(String ext) => const {
    'mp3',
    'm4a',
    'aac',
    'flac',
    'ogg',
    'wav',
    'opus',
    'mp4',
    'mkv',
    'webm',
    'mov',
    'avi',
  }.contains(ext);

  bool _isAudioExt(String ext) =>
      const {'mp3', 'm4a', 'aac', 'flac', 'ogg', 'wav', 'opus'}.contains(ext);

  String _prettyTitle(String path) {
    final fileName = p.basenameWithoutExtension(path);
    return fileName.replaceAll(RegExp(r'[_-]+'), ' ');
  }

  static const uuid = Uuid();
  static String newId() => uuid.v4();
}

final libraryProvider = NotifierProvider<LibraryNotifier, LibraryState>(
  LibraryNotifier.new,
);
