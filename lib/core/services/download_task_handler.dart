import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Minimal foreground task handler. The actual download work runs in the main
/// isolate; this just keeps the process alive and reports status.
@pragma('vm:entry-point')
class DownloadTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {
    FlutterForegroundTask.updateService(
      notificationTitle: 'MediaBrah',
      notificationText: 'Downloading tapes…',
    );
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}
