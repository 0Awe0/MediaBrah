import 'dart:convert';
import 'dart:io';

import 'library_repository.dart';
import 'storage_paths.dart';
import '../models/media_item.dart';

class JsonLibraryRepository implements LibraryRepository {
  JsonLibraryRepository({File? file}) : _fileOverride = file;

  final File? _fileOverride;

  Future<File> get _file async =>
      _fileOverride ?? await StoragePaths.libraryFile();

  Future<List<MediaItem>> _read() async {
    final file = await _file;
    if (!file.existsSync()) return <MediaItem>[];
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return <MediaItem>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <MediaItem>[];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(MediaItem.fromJson)
          .toList();
    } catch (_) {
      return <MediaItem>[];
    }
  }

  Future<void> _write(List<MediaItem> items) async {
    final file = await _file;
    await file.writeAsString(
      const JsonEncoder.withIndent('  ')
          .convert(items.map((e) => e.toJson()).toList()),
    );
  }

  @override
  Future<List<MediaItem>> loadAll() => _read();

  @override
  List<MediaItem> loadAllSync() {
    // Synchronous read using the resolved path.
    final path = _fileOverride?.path ?? _syncLibraryPath();
    final file = File(path);
    if (!file.existsSync()) return <MediaItem>[];
    try {
      final raw = file.readAsStringSync();
      if (raw.trim().isEmpty) return <MediaItem>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <MediaItem>[];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(MediaItem.fromJson)
          .toList();
    } catch (_) {
      return <MediaItem>[];
    }
  }

  String _syncLibraryPath() {
    return '${StoragePaths.appDataDirSync().path}${Platform.pathSeparator}library.json';
  }

  @override
  Future<void> saveAll(List<MediaItem> items) => _write(items);

  @override
  Future<MediaItem?> findById(String id) async {
    final items = await _read();
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<void> upsert(MediaItem item) async {
    final items = await _read();
    final index = items.indexWhere((e) => e.id == item.id);
    if (index >= 0) {
      items[index] = item;
    } else {
      items.add(item);
    }
    await _write(items);
  }

  @override
  Future<void> delete(String id) async {
    final items = await _read();
    items.removeWhere((e) => e.id == id);
    await _write(items);
  }

  @override
  Future<void> setFavorite(String id, bool value) async {
    final items = await _read();
    final index = items.indexWhere((e) => e.id == id);
    if (index >= 0) {
      items[index] = items[index].copyWith(isFavorite: value);
      await _write(items);
    }
  }

  @override
  Future<void> setPrivate(String id, bool value) async {
    final items = await _read();
    final index = items.indexWhere((e) => e.id == id);
    if (index >= 0) {
      items[index] = items[index].copyWith(isPrivate: value);
      await _write(items);
    }
  }

  @override
  Future<void> updateProgress(String id, int positionSeconds) async {
    final items = await _read();
    final index = items.indexWhere((e) => e.id == id);
    if (index >= 0) {
      items[index] = items[index].copyWith(positionSeconds: positionSeconds);
      await _write(items);
    }
  }

  @override
  Future<void> markPlayed(String id) async {
    final items = await _read();
    final index = items.indexWhere((e) => e.id == id);
    if (index >= 0) {
      items[index] = items[index].copyWith(
        lastPlayedAt: DateTime.now(),
        playCount: items[index].playCount + 1,
      );
      await _write(items);
    }
  }
}
