import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/cassette_colors.dart';
import 'core/theme/cassette_theme.dart';
import 'core/theme/cassette_tokens.dart';
import 'core/theme/theme_settings.dart';
import 'features/theme_preview/theme_preview_screen.dart';

class MediaBrahApp extends ConsumerWidget {
  const MediaBrahApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(themeSettingsProvider);
    final isAmoled = settings.mode == CassetteThemeMode.amoled;

    // On dark surfaces the brand coral is nudged toward cream so accent text
    // and outlines keep a readable contrast.
    final darkAccent = Color.lerp(
      settings.accent,
      CassettePalette.creamWhite,
      0.18,
    )!;

    return MaterialApp(
      title: 'MediaBrah',
      debugShowCheckedModeBanner: false,
      theme: CassetteTheme.light(accent: settings.accent),
      darkTheme: isAmoled
          ? CassetteTheme.amoled(accent: darkAccent)
          : CassetteTheme.dark(accent: darkAccent),
      themeMode: isAmoled ? ThemeMode.dark : settings.materialMode,
      themeAnimationDuration: CassetteMotion.slow,
      themeAnimationCurve: Curves.easeOutCubic,
      home: const ThemePreviewScreen(),
    );
  }
}
