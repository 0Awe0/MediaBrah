import 'dart:io';

import 'package:path/path.dart' as p;

/// Default place for finished tapes.
///
/// Windows uses the user's Downloads folder. Android gets its app-scoped media
/// folder from the Kotlin bridge later, so [defaultDirectory] is null there
/// until a folder is chosen in Settings.
abstract final class DownloadPaths {
  static const String appFolderName = 'MediaBrah';

  static String? get defaultDirectory {
    if (Platform.isWindows) {
      final home =
          Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
      if (home == null || home.isEmpty) return null;
      return p.join(home, 'Downloads', appFolderName);
    }
    return null;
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
}
