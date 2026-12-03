import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import 'download_task_handler.dart';

/// Wraps flutter_foreground_task so downloads can keep running when the app is
/// minimized on Android. On other platforms this is a no-op.
class ForegroundDownloadService {
  ForegroundDownloadService._();
  static final ForegroundDownloadService instance =
      ForegroundDownloadService._();

  bool _running = false;

  Future<void> start() async {
    if (_running) return;
    _running = true;
    try {
      // Android 13+ needs runtime permission before the download notification
      // can be shown. Older versions return immediately.
      await FlutterForegroundTask.requestNotificationPermission();
    } catch (_) {}
    FlutterForegroundTask.setTaskHandler(DownloadTaskHandler());
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'mediabrah_downloads',
        channelName: 'MediaBrah downloads',
        channelDescription: 'Keeps downloads running in the background',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(5000),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowWakeLock: true,
        allowWifiLock: false,
      ),
    );
    await FlutterForegroundTask.startService(
      serviceId: 500,
      notificationTitle: 'MediaBrah',
      notificationText: 'Downloading tapes…',
    );
  }

  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    await FlutterForegroundTask.stopService();
  }

  Future<void> update(String text) async {
    if (!_running) return;
    await FlutterForegroundTask.updateService(
      notificationTitle: 'MediaBrah',
      notificationText: text,
    );
  }
}
