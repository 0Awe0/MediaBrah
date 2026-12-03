import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Resolves the app's private data directory across platforms.
///
/// Windows/macOS/Linux resolve synchronously from environment variables. Android
/// has no useful `HOME`/`XDG_DATA_HOME`, so [initAndroid] must be awaited from
/// `main()` before any repository or preference is read. Without it the app
/// would try to write into a read-only executable directory and every library
/// write would silently fail.
class StoragePaths {
  StoragePaths._();

  static String? _androidDirOverride;

  /// Prepares the Android app-data directory. Safe to call on other platforms.
  static Future<void> initAndroid() async {
    if (!Platform.isAndroid) return;
    try {
      final support = await getApplicationSupportDirectory();
      final appDir = Directory(p.join(support.path, 'MediaBrah'));
      if (!appDir.existsSync()) {
        await appDir.create(recursive: true);
      }
      _androidDirOverride = appDir.path;
    } catch (_) {
      _androidDirOverride = null;
    }
  }

  static Directory appDataDirSync() {
    if (Platform.isAndroid && _androidDirOverride != null) {
      return Directory(_androidDirOverride!);
    }

    String? base;
    if (Platform.isWindows) {
      base =
          Platform.environment['APPDATA'] ??
          Platform.environment['LOCALAPPDATA'];
    } else if (Platform.isMacOS) {
      base = Platform.environment['HOME'];
      if (base != null) base = p.join(base, 'Library', 'Application Support');
    } else if (Platform.isAndroid) {
      // Fallback for the rare case where path_provider failed. The app cache
      // directory is always writable, so the app still works for this run.
      base = Directory.systemTemp.path;
    } else {
      base =
          Platform.environment['XDG_DATA_HOME'] ??
          (Platform.environment['HOME'] != null
              ? p.join(Platform.environment['HOME']!, '.local', 'share')
              : null);
    }
    if (base == null || base.isEmpty) {
      base = File(Platform.resolvedExecutable).parent.path;
    }
    final appDir = Directory(p.join(base, 'MediaBrah'));
    if (!appDir.existsSync()) {
      try {
        appDir.createSync(recursive: true);
      } catch (_) {}
    }
    return appDir;
  }

  static Future<Directory> appDataDir() async => appDataDirSync();

  static Future<File> libraryFile() async =>
      File(p.join(appDataDirSync().path, 'library.json'));

  static Future<File> playlistsFile() async =>
      File(p.join(appDataDirSync().path, 'playlists.json'));

  static Future<File> historyFile() async =>
      File(p.join(appDataDirSync().path, 'history.json'));

  static Future<File> settingsFile() async =>
      File(p.join(appDataDirSync().path, 'settings.json'));
}
