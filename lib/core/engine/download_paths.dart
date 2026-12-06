import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Default place for finished tapes.
///
/// Windows uses the user's Downloads folder. Android uses the app's private
/// storage (no runtime permissions needed); every candidate is scanned so
/// downloads from older app versions are not lost.
abstract final class DownloadPaths {
  static const String appFolderName = 'MediaBrah';

  static String? get defaultDirectory {
    if (Platform.isWindows) {
      final home =
          Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
      if (home == null || home.isEmpty) return null;
      return p.join(home, 'Downloads', appFolderName);
    }
    if (Platform.isAndroid) {
      return _androidDefaultDir;
    }
    return null;
  }

  static String? _androidDefaultDir;
  static List<String> _androidScanDirs = const <String>[];
  static const _androidChannel = MethodChannel('mediabrah/native');

  /// Writable app-specific directories on currently mounted removable volumes.
  static Future<List<String>> androidRemovableDirectories() async {
    if (!Platform.isAndroid) return const [];
    try {
      final roots = await _androidChannel.invokeListMethod<String>(
        'removableStorageDirectories',
      );
      return [
        for (final root in roots ?? const <String>[])
          p.join(root, appFolderName),
      ];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// The Android default/legacy directories and currently mounted SD cards.
  static Future<Set<String>> androidScanDirectories() async {
    if (!Platform.isAndroid) return const {};
    final paths = {..._androidScanDirs, ...await androidRemovableDirectories()};
    try {
      // Older versions suggested app-specific Music folders on every volume.
      final music = await getExternalStorageDirectories(
        type: StorageDirectory.music,
      );
      paths.addAll(music?.map((directory) => directory.path) ?? const []);
    } catch (_) {
      // Keep the regular app folders available if external storage fails.
    }
    return paths;
  }

  /// Initializes the Android default directory (must be called after Flutter
  /// init and before the download queue provider is first read).
  static Future<void> initAndroidDefaultDir() async {
    if (!Platform.isAndroid) return;
    final candidates = <String>[];
    try {
      // App-specific external storage is writable without permissions and is
      // easier to reach from a file manager than the private documents dir.
      final external = await getExternalStorageDirectory();
      if (external != null) {
        candidates.add(p.join(external.path, appFolderName));
      }
    } catch (_) {}
    try {
      final documents = await getApplicationDocumentsDirectory();
      candidates.add(p.join(documents.path, appFolderName));
    } catch (_) {}

    if (candidates.isEmpty) {
      _androidDefaultDir = null;
      _androidScanDirs = const <String>[];
      return;
    }

    _androidDefaultDir = candidates.first;
    _androidScanDirs = candidates.toSet().toList(growable: false);
    for (final dir in _androidScanDirs) {
      try {
        await ensureDirectory(dir);
      } catch (_) {}
    }
  }

  /// yt-dlp output template that keeps playlists tidy in their own folders.
  static String outputTemplate(String directory, {bool playlist = false}) {
    final folder = playlist
        ? p.join(directory, '%(playlist_title|Playlist)s')
        : directory;
    return p.join(folder, '%(title)s.%(ext)s');
  }

  static Future<Directory> ensureDirectory(String path) async {
    final directory = Directory(path);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  /// Verify that new files can be created before saving a folder preference
  /// or starting a download to storage that may have been disconnected.
  static Future<void> checkWritableDirectory(String path) async {
    final directory = await ensureDirectory(path);
    final probe = await directory.createTemp('.mediabrah-write-check-');
    await probe.delete();
  }
}
