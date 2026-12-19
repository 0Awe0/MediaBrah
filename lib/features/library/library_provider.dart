import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/audio/audio_provider.dart';
import '../../core/engine/download_paths.dart';
import '../../core/engine/local_media_info.dart';
import '../../core/models/media_item.dart';
import '../../core/player/deck_playback.dart';
import '../../core/settings/app_preferences.dart';
import '../../core/settings/ui_preferences.dart';
import '../../core/storage/json_library_repository.dart';
import '../../core/storage/library_repository.dart';
import '../../core/storage/storage_usage.dart';

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  return JsonLibraryRepository();
});

/// Folders searched for importable media: the platform default, Android app
/// folders and any folder picked in Settings.
final libraryScanDirectoriesProvider = FutureProvider<Set<String>>((ref) async {
  final dirs = <String>{};
  final defaultDir = DownloadPaths.defaultDirectory;
  if (defaultDir != null && defaultDir.isNotEmpty) dirs.add(defaultDir);
  dirs.addAll(await DownloadPaths.androidScanDirectories());
  final prefDir = ref.watch(
    appPreferencesProvider.select(
      (preferences) => preferences.downloadDirectory,
    ),
  );
  if (prefDir != null && prefDir.isNotEmpty) dirs.add(prefDir);
  return dirs;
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
    this.format,
    this.selectedId,
    this.vaultUnlocked = false,
  });

  final List<MediaItem> items;
  final bool loading;
  final String query;
  final LibrarySort sort;
  final LibraryFilter filter;
  final LibraryViewMode viewMode;
  final int selectedTab;
  final String? channel;

  /// Optional file-format filter such as `mp4` or `mp3`.
  final String? format;

  /// Tape highlighted in the wide desktop deck, restored across restarts.
  final String? selectedId;

  /// Whether tapes flagged private are currently revealed. Never persisted:
  /// the vault closes whenever the app starts or is hidden.
  final bool vaultUnlocked;

  LibraryState copyWith({
    List<MediaItem>? items,
    bool? loading,
    String? query,
    LibrarySort? sort,
    LibraryFilter? filter,
    LibraryViewMode? viewMode,
    int? selectedTab,
    String? channel,
    String? format,
    String? selectedId,
    bool? vaultUnlocked,
    bool clearChannel = false,
    bool clearFormat = false,
    bool clearSelection = false,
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
      format: clearFormat ? null : (format ?? this.format),
      selectedId: clearSelection ? null : (selectedId ?? this.selectedId),
      vaultUnlocked: vaultUnlocked ?? this.vaultUnlocked,
    );
  }

  /// The tape currently highlighted in the wide deck, if still in the library.
  MediaItem? get selected {
    if (selectedId != null) {
      for (final item in items) {
        if (item.id == selectedId && isRevealed(item)) return item;
      }
    }
    return null;
  }

  /// True when [item] may be shown in the current UI. Private tapes stay
  /// hidden until the vault is unlocked.
  bool isRevealed(MediaItem item) => !item.isPrivate || vaultUnlocked;

  /// Every tape the current session is allowed to show.
  List<MediaItem> get revealed =>
      items.where(isRevealed).toList(growable: false);

  /// How many tapes are hidden in the private vault.
  int get vaultCount => items.where((item) => item.isPrivate).length;

  List<MediaItem> get visible {
    final search = query.trim().isEmpty ? '' : query.toLowerCase();
    final selectedFormat = format?.toLowerCase() ?? '';
    // A saved artist can disappear after retagging or relocking the vault.
    final selectedChannel = channel != null && channels.contains(channel)
        ? channel
        : null;
    var result = items.where((item) {
      if (!isRevealed(item)) return false;
      if (selectedChannel != null &&
          item.channel != selectedChannel &&
          item.artistLabel != selectedChannel) {
        return false;
      }
      if (selectedFormat.isNotEmpty &&
          item.format.toLowerCase() != selectedFormat) {
        return false;
      }
      if (filter == LibraryFilter.video && item.kind != MediaKind.video) {
        return false;
      }
      if (filter == LibraryFilter.audio && item.kind != MediaKind.audio) {
        return false;
      }
      return search.isEmpty || item.matchesSearch(search);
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
      revealed.where((e) => e.isFavorite).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<MediaItem> get recentlyPlayed =>
      (revealed.where((e) => e.lastPlayedAt != null).toList()
            ..sort((a, b) => b.lastPlayedAt!.compareTo(a.lastPlayedAt!)))
          .take(20)
          .toList();

  List<String> get channels => ({
    for (final item in revealed) ...[?item.channel, ?item.artistLabel],
  }.toList()..sort());

  /// Distinct file formats in the library, e.g. `mp4`, `mp3`, `mkv`.
  List<String> get formats =>
      (revealed
          .map((e) => e.format.toLowerCase())
          .where((value) => value.isNotEmpty)
          .toSet()
          .toList()
        ..sort());
}

enum LibraryViewMode { grid, list }

class LibraryNotifier extends Notifier<LibraryState> {
  LibraryNotifier() : super();

  bool _autoScanScheduled = false;
  Future<int>? _activeScan;
  bool _refreshingKnownFiles = false;

  @override
  LibraryState build() {
    final repo = ref.read(libraryRepositoryProvider);
    final items = repo.loadAllSync();
    final cleaned = _sanitize(items);
    if (cleaned.length != items.length) {
      // Drop obviously invalid or duplicated entries so they stop showing up.
      unawaited(repo.saveAll(cleaned));
    }
    // Discover files once per session. Re-probing the existing library while
    // the user opens the app competes with scrolling and playback.
    if (!_autoScanScheduled) {
      _autoScanScheduled = true;
      unawaited(Future.microtask(() => _autoImportFromDownloads()));
    }
    final saved = UiPreferences().read('library');
    return LibraryState(
      items: cleaned,
      sort:
          LibrarySort.values
              .where((v) => v.name == saved['sort'])
              .firstOrNull ??
          LibrarySort.date,
      filter:
          LibraryFilter.values
              .where((v) => v.name == saved['filter'])
              .firstOrNull ??
          LibraryFilter.all,
      viewMode:
          LibraryViewMode.values
              .where((v) => v.name == saved['view'])
              .firstOrNull ??
          LibraryViewMode.grid,
      selectedTab: (saved['tab'] as int? ?? 0).clamp(0, 4),
      selectedId: saved['selectedId'] as String?,
      channel: saved['channel'] as String?,
      format: saved['format'] as String?,
    );
  }

  Future<void> _autoImportFromDownloads() async {
    if (ref.mounted) await scanAndImportDownloads(refreshKnownFiles: false);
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
      // One post can produce several videos or separate audio/video files.
      final key = item.localPath.isNotEmpty
          ? _pathKey(item.localPath)
          : item.sourceUrl ?? '';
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

  static const _ignoredSection = 'libraryIgnoredPaths';

  static String _pathKey(String path) {
    final normalized = p.normalize(path);
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  static Set<String> _readIgnoredPaths() {
    final raw = UiPreferences().read(_ignoredSection)['paths'];
    if (raw is! List) return <String>{};
    return raw.whereType<String>().toSet();
  }

  static void _writeIgnoredPaths(Set<String> paths) {
    final sorted = paths.toList()..sort();
    UiPreferences().write(_ignoredSection, {'paths': sorted});
  }

  Future<void> add(MediaItem item) async {
    final repo = ref.read(libraryRepositoryProvider);
    if (item.localPath.trim().isNotEmpty) {
      final ignored = _readIgnoredPaths()..remove(_pathKey(item.localPath));
      _writeIgnoredPaths(ignored);
    }
    await repo.upsert(item);
    await _load();
  }

  Future<void> remove(String id) async {
    final repo = ref.read(libraryRepositoryProvider);
    final item = state.items.where((entry) => entry.id == id).firstOrNull;
    if (item != null && item.localPath.trim().isNotEmpty) {
      final ignored = _readIgnoredPaths()..add(_pathKey(item.localPath));
      _writeIgnoredPaths(ignored);
    }
    await repo.delete(id);
    await _load();
  }

  bool _mediaPath(String path) =>
      p.isAbsolute(path) &&
      _isMediaExt(p.extension(path).toLowerCase().replaceFirst('.', ''));

  /// Older versions recorded the paths of hidden files, not their metadata.
  /// Show only files still on disk and not subsequently reimported.
  Future<List<({String path, int bytes})>> removedFiles() async {
    final indexed = state.items.map((item) => _pathKey(item.localPath)).toSet();
    final files = <({String path, int bytes})>[];
    for (final path in _readIgnoredPaths().difference(indexed)) {
      if (!_mediaPath(path)) continue;
      final stat = await FileStat.stat(path);
      if (stat.type == FileSystemEntityType.file) {
        files.add((path: path, bytes: stat.size));
      }
    }
    files.sort((a, b) => b.bytes.compareTo(a.bytes));
    return files;
  }

  /// A null id is only valid for a previously removed file. Never forget an
  /// indexed tape when its drive is disconnected or deletion fails.
  Future<void> deleteFromDevice(String path, {String? id}) async {
    final repo = ref.read(libraryRepositoryProvider);
    final key = _pathKey(path);
    final indexed = state.items.where(
      (item) => _pathKey(item.localPath) == key,
    );
    final allowed = id == null
        ? indexed.isEmpty && _readIgnoredPaths().contains(key)
        : indexed.length == 1 &&
              indexed.single.id == id &&
              state.isRevealed(indexed.single);
    if (!allowed ||
        !_mediaPath(path) ||
        await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.file) {
      throw FileSystemException('Media file unavailable', path);
    }

    await ref.read(audioHandlerProvider)?.releaseFile(path);
    if (ref.read(deckPlaybackProvider.exists)) {
      final deck = ref.read(deckPlaybackProvider);
      if (deck.current != null && _pathKey(deck.current!.localPath) == key) {
        await deck.stop();
      } else {
        for (final item in deck.queue.where(
          (item) => _pathKey(item.localPath) == key,
        )) {
          deck.removeFromQueue(item.id);
        }
      }
    }
    await File(path).delete();
    if (id != null) await repo.delete(id);
    final ignored = _readIgnoredPaths();
    if (ignored.remove(key)) _writeIgnoredPaths(ignored);
    if (ref.mounted) await _load();
  }

  /// Clears the saved index while leaving media files on disk.
  Future<void> clearAll() async {
    final repo = ref.read(libraryRepositoryProvider);
    await repo.saveAll(const <MediaItem>[]);
    _writeIgnoredPaths(<String>{});
    if (!ref.mounted) return;
    state = state.copyWith(
      items: const <MediaItem>[],
      loading: false,
      clearChannel: true,
      clearFormat: true,
      clearSelection: true,
      vaultUnlocked: false,
    );
  }

  Future<void> toggleFavorite(String id) async {
    final repo = ref.read(libraryRepositoryProvider);
    final item = state.items.firstWhere((e) => e.id == id);
    await repo.setFavorite(id, !item.isFavorite);
    await _load();
  }

  Future<void> setPrivate(String id, bool value) async {
    final repo = ref.read(libraryRepositoryProvider);
    await repo.setPrivate(id, value);
    if (value) {
      // A vaulted tape must leave every active queue, not just the shelf.
      try {
        final audio = ref.read(audioHandlerProvider);
        if (audio != null) {
          await audio.hidePrivateTracks({id}, includeCurrent: true);
        }
        final deck = ref.read(deckPlaybackProvider);
        if (deck.current?.id == id) {
          await deck.stop();
        } else {
          deck.removeFromQueue(id);
        }
      } catch (_) {
        // The visibility change below still hides the tape from the shelf.
      }
    }
    await _load();
  }

  /// Reveals tapes flagged private for this session.
  void unlockVault() {
    if (state.vaultUnlocked) return;
    state = state.copyWith(vaultUnlocked: true);
  }

  /// Hides private tapes again. Called when the user locks the vault or the
  /// app leaves the foreground.
  void lockVault() {
    if (!state.vaultUnlocked) return;
    state = state.copyWith(vaultUnlocked: false);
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
    var removed = 0;
    for (final item in candidates) {
      // Missing or read-only volumes must not erase the index entry.
      if (!_deleteIfPresent(item.localPath)) continue;
      if (item.thumbnailPath != null) {
        _deleteIfPresent(item.thumbnailPath!);
      }
      await repo.delete(item.id);
      removed++;
    }
    await _load();
    return removed;
  }

  bool _deleteIfPresent(String path) {
    if (path.isEmpty) return false;
    try {
      final file = File(path);
      if (!file.existsSync()) return false;
      file.deleteSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  void setQuery(String q) => state = state.copyWith(query: q);
  void _saveView() => UiPreferences().write('library', {
    'sort': state.sort.name,
    'filter': state.filter.name,
    'view': state.viewMode.name,
    'tab': state.selectedTab,
    'channel': state.channel,
    'format': state.format,
    'selectedId': state.selectedId,
  });
  void setSort(LibrarySort s) {
    state = state.copyWith(sort: s);
    _saveView();
  }

  void setFilter(LibraryFilter f) {
    state = state.copyWith(filter: f);
    _saveView();
  }

  void setViewMode(LibraryViewMode m) {
    state = state.copyWith(viewMode: m);
    _saveView();
  }

  void setChannel(String? channel) {
    state = channel == null || channel.isEmpty
        ? state.copyWith(clearChannel: true)
        : state.copyWith(channel: channel);
    _saveView();
  }

  void setFormat(String? format) {
    state = format == null || format.isEmpty
        ? state.copyWith(clearFormat: true)
        : state.copyWith(format: format);
    _saveView();
  }

  void setTab(int i) {
    state = state.copyWith(selectedTab: i);
    _saveView();
  }

  /// Highlights [id] in the wide desktop deck without changing filters.
  void select(String id) {
    if (state.selectedId == id) return;
    state = state.copyWith(selectedId: id);
    _saveView();
  }

  /// Scans download folders. Returns the number of tapes added or updated.
  ///
  /// Also refreshes known MP3 tags, even for tapes in an older download folder.
  Future<int> scanAndImportDownloads({bool refreshKnownFiles = true}) {
    final active = _activeScan;
    if (active != null) {
      if (!refreshKnownFiles || _refreshingKnownFiles) return active;
      return active.then((added) async {
        return ref.mounted ? added + await scanAndImportDownloads() : added;
      });
    }
    _refreshingKnownFiles = refreshKnownFiles;
    return _activeScan = _scanDownloads(refreshKnownFiles: refreshKnownFiles)
        .whenComplete(() {
          _activeScan = null;
          _refreshingKnownFiles = false;
        });
  }

  Future<int> _scanDownloads({required bool refreshKnownFiles}) async {
    final repo = ref.read(libraryRepositoryProvider);
    final existingByPath = {
      for (final item in state.items)
        if (item.localPath.isNotEmpty) item.localPath: item,
    };
    final ignored = _readIgnoredPaths();

    // Collect every folder that can contain MediaBrah media: the platform
    // default, Android's app-specific folders (current and legacy), and any
    // folder the user picked in Settings.
    final dirsToScan = await ref.read(libraryScanDirectoriesProvider.future);

    var changed = 0;
    final scannedPaths = <String>{};
    for (final downloadDir in dirsToScan) {
      final dir = Directory(downloadDir);
      if (!await dir.exists()) continue;
      try {
        await for (final entity in dir.list(recursive: true)) {
          if (entity is! File) continue;
          final ext = p
              .extension(entity.path)
              .toLowerCase()
              .replaceFirst('.', '');
          if (!_isMediaExt(ext)) continue;
          if (ignored.contains(_pathKey(entity.path))) continue;
          if (!refreshKnownFiles && existingByPath.containsKey(entity.path)) {
            continue;
          }
          if (!scannedPaths.add(entity.path)) continue;
          try {
            if (await _importOrRepair(entity, existingByPath, repo)) changed++;
          } catch (_) {
            // A single unreadable file must not abort the whole scan.
          }
        }
      } catch (_) {
        // Skip folders we cannot read.
      }
    }
    for (final item
        in refreshKnownFiles ? existingByPath.values : const <MediaItem>[]) {
      if (!item.isMp3 || !scannedPaths.add(item.localPath)) continue;
      if (ignored.contains(_pathKey(item.localPath))) continue;
      try {
        if (await _importOrRepair(File(item.localPath), existingByPath, repo)) {
          changed++;
        }
      } catch (_) {
        // Previously indexed tapes may be missing or on a disconnected card.
      }
    }
    if (changed > 0 && ref.mounted) await _load();
    return changed;
  }

  /// Imports files chosen from outside the app. Files are copied into the
  /// download folder first so the library keeps working if the source is a
  /// temporary picker cache.
  Future<int> importLocalFiles(Iterable<String> paths) async {
    final repo = ref.read(libraryRepositoryProvider);
    final existingByPath = {
      for (final item in state.items)
        if (item.localPath.isNotEmpty) item.localPath: item,
    };
    final targetDir =
        AppPreferencesStore.read().downloadDirectory ??
        DownloadPaths.defaultDirectory;
    if (targetDir == null || targetDir.isEmpty) {
      throw StateError('Choose a download folder before importing media.');
    }
    var added = 0;

    for (final path in paths) {
      try {
        final source = File(path);
        if (!source.existsSync()) continue;
        final ext = p.extension(path).toLowerCase().replaceFirst('.', '');
        if (!_isMediaExt(ext)) continue;

        var targetPath = path;
        final folder = Directory(targetDir);
        if (!folder.existsSync()) await folder.create(recursive: true);
        final alreadyThere =
            p.equals(p.dirname(path), targetDir) || p.isWithin(targetDir, path);
        if (!alreadyThere) {
          final name = _uniqueFileName(targetDir, p.basename(path));
          final target = File(p.join(targetDir, name));
          await source.copy(target.path);
          targetPath = target.path;
        }

        if (existingByPath.containsKey(targetPath)) continue;
        final ignored = _readIgnoredPaths();
        if (ignored.remove(_pathKey(targetPath))) _writeIgnoredPaths(ignored);
        final info = await extractLocalMediaInfo(targetPath);
        final item = await _itemForFile(File(targetPath), ext, info);
        await repo.upsert(item);
        existingByPath[targetPath] = item;
        added++;
      } catch (_) {
        // Skip files that cannot be copied or read.
      }
    }
    if (added > 0) await _load();
    return added;
  }

  Future<bool> _importOrRepair(
    File file,
    Map<String, MediaItem> existingByPath,
    LibraryRepository repo,
  ) async {
    final ext = p.extension(file.path).toLowerCase().replaceFirst('.', '');
    final info = await extractLocalMediaInfo(file.path);
    final existing = existingByPath[file.path];

    if (existing != null) {
      if (info == null) return false;
      return repo.update(existing.id, (current) {
        return p.equals(current.localPath, file.path)
            ? info.applyTo(current)
            : current;
      });
    }

    final item = await _itemForFile(file, ext, info);
    await repo.upsert(item);
    existingByPath[file.path] = item;
    return true;
  }

  Future<MediaItem> _itemForFile(
    File file,
    String ext,
    LocalMediaInfo? info,
  ) async {
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file) {
      throw FileSystemException('Media file is no longer available', file.path);
    }
    final item = MediaItem(
      id: Uuid().v4(),
      title: _prettyTitle(file.path),
      localPath: file.path,
      kind: _isAudioExt(ext) ? MediaKind.audio : MediaKind.video,
      format: ext,
      createdAt: stat.modified,
      sizeBytes: stat.size,
    );
    return info?.applyTo(item) ?? item;
  }

  String _uniqueFileName(String directory, String fileName) {
    var candidate = fileName;
    var index = 2;
    final base = p.basenameWithoutExtension(fileName);
    final extension = p.extension(fileName);
    while (File(p.join(directory, candidate)).existsSync()) {
      candidate = '$base ($index)$extension';
      index++;
    }
    return candidate;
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
    'm4v',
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
