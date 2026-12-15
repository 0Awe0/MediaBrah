import 'dart:io';

import 'package:path/path.dart' as p;

/// Locates the engine binaries that ship next to the app executable.
///
/// The binaries are downloaded by `tool/fetch_engine.ps1` into
/// `windows/runner/resources/engine/` and copied next to `mediabrah.exe` by
/// the Windows build. They are never committed.
abstract final class EnginePaths {
  static const String folderName = 'engine';

  static Directory get directory {
    final executable = File(Platform.resolvedExecutable);
    return Directory(p.join(executable.parent.path, folderName));
  }

  static String get ytDlpPath => p.join(directory.path, _binary('yt-dlp'));
  static String get ffmpegPath => p.join(directory.path, _binary('ffmpeg'));
  static String get ffprobePath => p.join(directory.path, _binary('ffprobe'));

  /// QuickJS-NG, used by yt-dlp to solve YouTube's JavaScript challenges.
  ///
  /// yt-dlp looks for `qjs.exe` next to its own executable, so no path flag is
  /// needed beyond enabling the runtime.
  static String get quickJsPath => p.join(directory.path, _binary('qjs'));

  /// True when the bundled binaries are present and ready to run.
  static bool get hasYtDlp => File(ytDlpPath).existsSync();
  static bool get hasFfmpeg => File(ffmpegPath).existsSync();
  static bool get hasQuickJs => File(quickJsPath).existsSync();

  static String _binary(String name) {
    return Platform.isWindows ? '$name.exe' : name;
  }
}
