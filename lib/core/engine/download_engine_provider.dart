import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'download_engine.dart';
import 'android_download_engine.dart';
import 'android_yt_dlp.dart';
import 'yt_dlp_engine.dart';

/// The extraction engine for the current platform.
///
/// Both platforms use yt-dlp for supported YouTube links. Android handles
/// direct files through its local downloader.
final downloadEngineProvider = Provider<DownloadEngine>((ref) {
  if (Platform.isWindows) {
    return YtDlpEngine.bundled();
  }
  if (Platform.isAndroid) {
    Future<YtDlpEngine>? prepared;
    return AndroidDownloadEngine(
      prepareYouTubeEngine: () =>
          prepared ??= prepareAndroidYtDlp().onError<Object>((error, stack) {
            prepared = null;
            Error.throwWithStackTrace(error, stack);
          }),
    );
  }
  return const UnavailableEngine(
    'This platform does not have a download engine yet.',
  );
});
