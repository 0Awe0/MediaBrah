import 'dart:io';

import 'package:path/path.dart' as p;

/// Resolves the app's private data directory across platforms without relying
/// on platform channels, so it works in tests and on desktop alike.
class StoragePaths {
  StoragePaths._();

  static Directory appDataDirSync() {
    String? base;
    if (Platform.isWindows) {
      base =
          Platform.environment['APPDATA'] ??
          Platform.environment['LOCALAPPDATA'];
    } else if (Platform.isMacOS) {
      base = Platform.environment['HOME'];
      if (base != null) base = p.join(base, 'Library', 'Application Support');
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
