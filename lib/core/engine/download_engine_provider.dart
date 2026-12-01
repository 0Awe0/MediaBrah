import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'download_engine.dart';
import 'yt_dlp_engine.dart';

/// The extraction engine for the current platform.
///
/// Windows runs the bundled yt-dlp binary. Android will swap in the Kotlin
/// bridge; until then it reports a friendly error instead of crashing.
final downloadEngineProvider = Provider<DownloadEngine>((ref) {
  if (Platform.isWindows) {
    return YtDlpEngine.bundled();
  }
  return const UnavailableEngine(
    'The Android download engine is still being wired up. '
    'Try MediaBrah on Windows for now.',
  );
});
