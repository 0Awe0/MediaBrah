import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/services/sound_service.dart';
import 'core/theme/cassette_colors.dart';
import 'features/lock/lock_screen.dart';
import 'core/theme/cassette_theme.dart';
import 'core/theme/cassette_tokens.dart';
import 'core/theme/theme_settings.dart';
import 'features/legal/legal_notice_gate.dart';

class MediaBrahApp extends ConsumerWidget {
  const MediaBrahApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(themeSettingsProvider);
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
      theme: CassetteTheme.light(accent: settings.accent),
      darkTheme: isAmoled
          ? CassetteTheme.amoled(accent: darkAccent)
          : CassetteTheme.dark(accent: darkAccent),
      themeMode: isAmoled ? ThemeMode.dark : settings.materialMode,
      themeAnimationDuration: CassetteMotion.slow,
      themeAnimationCurve: Curves.easeOutCubic,
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return LegalNoticeGate(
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
        );
      },
    );
  }
}
