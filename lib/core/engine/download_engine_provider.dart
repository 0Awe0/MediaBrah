import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'download_engine.dart';
import 'android_download_engine.dart';
import 'yt_dlp_engine.dart';

/// The extraction engine for the current platform.
///
/// Windows runs the bundled yt-dlp binary. Android uses youtube_explode_dart
/// for YouTube and direct media URLs.
final downloadEngineProvider = Provider<DownloadEngine>((ref) {
  if (Platform.isWindows) {
    return YtDlpEngine.bundled();
  }
  if (Platform.isAndroid) {
    return AndroidDownloadEngine();
  }
  return const UnavailableEngine(
    'This platform does not have a download engine yet.',
  );
});
