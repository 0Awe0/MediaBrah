import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/audio/audio_handler.dart';
import 'core/audio/audio_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  MediaBrahAudioHandler? handler;
  try {
    handler = await AudioService.init(
      builder: () => MediaBrahAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.mediabrah.channel.audio',
        androidNotificationChannelName: 'MediaBrah playback',
        androidNotificationOngoing: true,
      ),
    );
  } catch (_) {
    handler = null;
  }

  runApp(
    ProviderScope(
      overrides: [
        audioHandlerProvider.overrideWithValue(handler),
      ],
      child: const MediaBrahApp(),
    ),
  );
}