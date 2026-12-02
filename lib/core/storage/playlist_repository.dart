import 'dart:convert';
import 'dart:io';

import 'storage_paths.dart';
import '../models/playlist.dart';

abstract class PlaylistRepository {
  Future<List<Playlist>> loadAll();
  List<Playlist> loadAllSync();
  Future<void> saveAll(List<Playlist> playlists);
  Future<void> upsert(Playlist playlist);
  Future<void> delete(String id);
}

class JsonPlaylistRepository implements PlaylistRepository {
  JsonPlaylistRepository({File? file}) : _fileOverride = file;
  final File? _fileOverride;

  File get _fileSync =>
      _fileOverride ??
      File('${StoragePaths.appDataDirSync().path}/playlists.json');

  Future<File> get _file async => _fileSync;

  List<Playlist> _readSync() {
    final file = _fileSync;
    if (!file.existsSync()) return <Playlist>[];
    try {
      final raw = file.readAsStringSync();
      if (raw.trim().isEmpty) return <Playlist>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Playlist>[];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(Playlist.fromJson)
          .toList();
    } catch (_) {
      return <Playlist>[];
    }
  }

  Future<List<Playlist>> _read() async => _readSync();

  Future<void> _write(List<Playlist> items) async {
    final file = await _file;
    final dir = file.parent;
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final json = const JsonEncoder.withIndent('  ')
        .convert(items.map((e) => e.toJson()).toList());
    await file.writeAsString(json);
  }

  @override
  Future<List<Playlist>> loadAll() => _read();

  @override
  List<Playlist> loadAllSync() => _readSync();

  @override
  Future<void> saveAll(List<Playlist> playlists) => _write(playlists);

  @override
  Future<void> upsert(Playlist playlist) async {
    final items = await _read();
    final index = items.indexWhere((e) => e.id == playlist.id);
    if (index >= 0) {
      items[index] = playlist;
    } else {
      items.add(playlist);
    }
    try {
      await _write(items);
    } catch (e) {
      throw Exception('Failed to write playlist file: $e');
    }
  }

  @override
  Future<void> delete(String id) async {
    final items = await _read();
    items.removeWhere((e) => e.id == id);
    await _write(items);
  }
}
