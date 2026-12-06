import 'dart:convert';
import 'dart:io';

import 'library_repository.dart';
import 'storage_paths.dart';
import '../models/media_item.dart';

class JsonLibraryRepository implements LibraryRepository {
  JsonLibraryRepository({File? file}) : _fileOverride = file;

  final File? _fileOverride;
  // Instances may share the same library (for example, a scan and playback).
  static Future<void> _pendingWrite = Future<void>.value();

  Future<T> _serializeWrite<T>(Future<T> Function() action) {
    final result = _pendingWrite.then((_) => action());
    _pendingWrite = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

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
    final stage = await file.parent.createTemp('.library-');
    try {
      final staged = File('${stage.path}${Platform.pathSeparator}library.json');
      await staged.writeAsString(
        const JsonEncoder.withIndent('  ')
            .convert(items.map((e) => e.toJson()).toList()),
      );
      await staged.rename(file.path);
    } finally {
      await stage.delete(recursive: true);
    }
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
  Future<void> saveAll(List<MediaItem> items) =>
      _serializeWrite(() => _write(items));

  @override
  Future<MediaItem?> findById(String id) async {
    final items = await _read();
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<void> upsert(MediaItem item) => _serializeWrite(() async {
    final items = await _read();
    final index = items.indexWhere((e) => e.id == item.id);
    if (index >= 0) {
      items[index] = item;
    } else {
      items.add(item);
    }
    await _write(items);
  });

  @override
  Future<void> delete(String id) => _serializeWrite(() async {
    final items = await _read();
    items.removeWhere((e) => e.id == id);
    await _write(items);
  });

  @override
  Future<bool> update(String id, MediaItem Function(MediaItem) transform) =>
      _serializeWrite(() async {
        final items = await _read();
        final index = items.indexWhere((e) => e.id == id);
        if (index < 0) return false;
        final previous = items[index];
        final next = transform(previous);
        if (identical(previous, next)) return false;
        items[index] = next;
        await _write(items);
        return true;
      });

  @override
  Future<void> setFavorite(String id, bool value) async {
    await update(id, (item) => item.copyWith(isFavorite: value));
  }

  @override
  Future<void> setPrivate(String id, bool value) async {
    await update(id, (item) => item.copyWith(isPrivate: value));
  }

  @override
  Future<void> updateProgress(String id, int positionSeconds) async {
    await update(id, (item) => item.copyWith(positionSeconds: positionSeconds));
  }

  @override
  Future<void> markPlayed(String id) async {
    await update(
      id,
      (item) => item.copyWith(
        lastPlayedAt: DateTime.now(),
        playCount: item.playCount + 1,
      ),
    );
  }
}
