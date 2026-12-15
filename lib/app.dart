import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/audio/audio_provider.dart';
import 'core/router/app_router.dart';
import 'core/services/sound_service.dart';
import 'core/theme/cassette_colors.dart';
import 'features/lock/lock_screen.dart';
import 'features/library/library_provider.dart';
import 'core/theme/cassette_theme.dart';
import 'core/theme/cassette_tokens.dart';
import 'core/theme/theme_settings.dart';
import 'features/legal/legal_notice_gate.dart';

class MediaBrahApp extends ConsumerStatefulWidget {
  const MediaBrahApp({super.key});

  @override
  ConsumerState<MediaBrahApp> createState() => _MediaBrahAppState();
}

class _MediaBrahAppState extends ConsumerState<MediaBrahApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Close the private vault wherever the user is when the app backgrounds.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      ref.read(libraryProvider.notifier).lockVault();
    }
  }

  @override
  Widget build(BuildContext context) {
    final audio = ref.watch(audioHandlerProvider);
    if (audio != null) {
      ref.listen(libraryProvider.select((state) => state.vaultUnlocked), (
        previous,
        unlocked,
      ) {
        if (previous == true && !unlocked) {
          final privateIds = {
            for (final item in ref.read(libraryProvider).items)
              if (item.isPrivate) item.id,
          };
          unawaited(
            audio.hidePrivateTracks(privateIds).catchError((Object _) {}),
          );
        }
      });
    }
    final settings = ref.watch(themeSettingsProvider);
    final reduceMotion =
        settings.reduceMotion || CassetteMotion.reduced(context);
    SoundService.instance.setEnabled(settings.soundsEnabled);
    final router = ref.watch(appRouterProvider);
    final isAmoled = settings.mode == CassetteThemeMode.amoled;

    // On dark surfaces the brand coral is nudged toward cream so accent text
    // and outlines keep a readable contrast.
    final darkAccent = Color.lerp(
      settings.accent,
      CassettePalette.creamWhite,
      0.18,
    )!;

    return MaterialApp.router(
      title: 'MediaBrah',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: CassetteTheme.light(
        accent: settings.accent,
        reduceMotion: reduceMotion,
        textSize: settings.textSize,
        density: settings.density,
      ),
      darkTheme: isAmoled
          ? CassetteTheme.amoled(
              accent: darkAccent,
              reduceMotion: reduceMotion,
              textSize: settings.textSize,
              density: settings.density,
            )
          : CassetteTheme.dark(
              accent: darkAccent,
              reduceMotion: reduceMotion,
              textSize: settings.textSize,
              density: settings.density,
            ),
      themeMode: isAmoled ? ThemeMode.dark : settings.materialMode,
      themeAnimationDuration: reduceMotion
          ? Duration.zero
          : CassetteMotion.fast,
      themeAnimationCurve: Curves.easeOutCubic,
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: LegalNoticeGate(
            child: LockGate(
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  systemNavigationBarColor: Colors.transparent,
                  systemNavigationBarDividerColor: Colors.transparent,
                  systemNavigationBarContrastEnforced: false,
                  statusBarIconBrightness: isDark
                      ? Brightness.light
                      : Brightness.dark,
                  systemNavigationBarIconBrightness: isDark
                      ? Brightness.light
                      : Brightness.dark,
                ),
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}
