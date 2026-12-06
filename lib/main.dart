import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'core/audio/audio_handler.dart';
import 'core/audio/audio_provider.dart';
import 'core/engine/download_paths.dart';
import 'core/services/connectivity_watcher.dart';
import 'core/storage/storage_paths.dart';
import 'features/downloads/download_queue.dart';

class _ConnectivityBootstrap extends ConsumerStatefulWidget {
  const _ConnectivityBootstrap({required this.child});

  final Widget child;

  @override
  ConsumerState<_ConnectivityBootstrap> createState() =>
      _ConnectivityBootstrapState();
}

class _ConnectivityBootstrapState extends ConsumerState<_ConnectivityBootstrap>
    with WidgetsBindingObserver {
  ConnectivityWatcher? _watcher;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _watcher = ConnectivityWatcher((allowed) {
        ref.read(downloadQueueProvider.notifier).setOnWifi(allowed);
      })..start();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watcher?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _watcher?.refresh();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _TrayListener extends TrayListener {
  @override
  void onTrayIconMouseDown() {
    windowManager.show();
    windowManager.focus();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    if (menuItem.key == 'show') {
      windowManager.show();
      windowManager.focus();
    } else if (menuItem.key == 'quit') {
      windowManager.destroy();
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    const windowOptions = WindowOptions(
      size: Size(1100, 720),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.normal,
    );
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  // Android has no HOME/XDG_DATA_HOME, so resolve the writable app-data and
  // download directories before any provider or repository reads them.
  if (Platform.isAndroid) {
    await StoragePaths.initAndroid();
    await DownloadPaths.initAndroidDefaultDir();
  }

  MediaBrahAudioHandler? handler;
  try {
    handler = await AudioService.init(
      builder: () => MediaBrahAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.mediabrah.channel.audio',
        androidNotificationChannelName: 'MediaBrah playback',
        // Keep the service in the foreground while paused so resuming from the
        // notification does not hit Android 12's background-start restriction.
        // A foreground service always keeps its notification ongoing.
        androidStopForegroundOnPause: false,
      ),
    );
  } catch (_) {
    handler = null;
  }

  if (Platform.isWindows) {
    try {
      await trayManager.setIcon('assets/icons/tray_icon.ico');
    } catch (_) {}
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'show', label: 'Show MediaBrah'),
          MenuItem.separator(),
          MenuItem(key: 'quit', label: 'Quit'),
        ],
      ),
    );
    trayManager.addListener(_TrayListener());
  }

  runApp(
    ProviderScope(
      overrides: [audioHandlerProvider.overrideWithValue(handler)],
      child: const _ConnectivityBootstrap(child: MediaBrahApp()),
    ),
  );
}
