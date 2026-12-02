import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Default place for finished tapes.
///
/// Windows uses the user's Downloads folder. Android uses the app's private
/// directory by default (no permissions needed), but users can pick any folder
/// via the Storage Access Framework.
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
      // Use app's private directory as default on Android
      // This is set synchronously via a static cache
      return _androidDefaultDir;
    }
    return null;
  }

  static String? _androidDefaultDir;

  /// Initializes the Android default directory (must be called after Flutter init).
  static Future<void> initAndroidDefaultDir() async {
    if (!Platform.isAndroid) return;
    try {
      final appDir = await getApplicationDocumentsDirectory();
      _androidDefaultDir = p.join(appDir.path, appFolderName);
      await ensureDirectory(_androidDefaultDir!);
    } catch (_) {
      _androidDefaultDir = null;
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
}
