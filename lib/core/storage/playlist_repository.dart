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

  // Instances may share the same playlists file; writes are serialized and
  // staged through a temporary file before replacing the original.
  static Future<void> _pendingWrite = Future<void>.value();

  Future<T> _serializeWrite<T>(Future<T> Function() action) {
    final result = _pendingWrite.then((_) => action());
    _pendingWrite = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  File get _fileSync =>
      _fileOverride ??
      File('${StoragePaths.appDataDirSync().path}/playlists.json');

  Future<File> get _file async => _fileSync;

  List<Playlist> _decode(String raw) {
    if (raw.trim().isEmpty) return <Playlist>[];
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('Playlist file is not a JSON list.');
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(Playlist.fromJson)
        .toList();
  }

  List<Playlist> _readSync() {
    final file = _fileSync;
    if (!file.existsSync()) return <Playlist>[];
    try {
      return _decode(file.readAsStringSync());
    } catch (_) {
      // Keep startup resilient; writes use the strict reader below so a
      // corrupt file is never silently replaced with an empty list.
      return <Playlist>[];
    }
  }

  /// Reads existing playlists for a read-modify-write edit. A corrupt file
  /// throws instead of being treated as empty and overwritten.
  Future<List<Playlist>> _readForEdit() async {
    final file = await _file;
    if (!file.existsSync()) return <Playlist>[];
    final raw = await file.readAsString();
    try {
      return _decode(raw);
    } catch (e) {
      throw Exception('Saved mixtapes could not be read: $e');
    }
  }

  Future<List<Playlist>> _read() async {
    try {
      final file = await _file;
      if (!file.existsSync()) return <Playlist>[];
      return _decode(await file.readAsString());
    } catch (_) {
      return <Playlist>[];
    }
  }

  Future<void> _write(List<Playlist> items) async {
    final file = await _file;
    final dir = file.parent;
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final json = const JsonEncoder.withIndent('  ')
        .convert(items.map((e) => e.toJson()).toList());
    final stage = await dir.createTemp('.playlists-');
    try {
      final staged = File('${stage.path}${Platform.pathSeparator}playlists.json');
      await staged.writeAsString(json);
      await staged.rename(file.path);
    } finally {
      await stage.delete(recursive: true);
    }
  }

  @override
  Future<List<Playlist>> loadAll() => _read();

  @override
  List<Playlist> loadAllSync() => _readSync();

  @override
  Future<void> saveAll(List<Playlist> playlists) =>
      _serializeWrite(() => _write(playlists));

  @override
  Future<void> upsert(Playlist playlist) => _serializeWrite(() async {
    final items = await _readForEdit();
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
  });

  @override
  Future<void> delete(String id) => _serializeWrite(() async {
    final items = await _readForEdit();
    items.removeWhere((e) => e.id == id);
    await _write(items);
  });
}
