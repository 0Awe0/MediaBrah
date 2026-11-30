import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cassette_colors.dart';

/// The user-facing appearance choices. Persisted in Settings (Step 8);
/// for now they live in memory so the theme can be previewed.
enum CassetteThemeMode { system, light, dark, amoled }

@immutable
class ThemeSettings {
  const ThemeSettings({
    this.mode = CassetteThemeMode.system,
    this.accent = CassettePalette.coral,
    this.soundsEnabled = true,
    this.reduceMotion = false,
  });

  final CassetteThemeMode mode;
  final Color accent;
  final bool soundsEnabled;
  final bool reduceMotion;

  ThemeMode get materialMode {
    return switch (mode) {
      CassetteThemeMode.system => ThemeMode.system,
      CassetteThemeMode.light => ThemeMode.light,
      CassetteThemeMode.dark => ThemeMode.dark,
      CassetteThemeMode.amoled => ThemeMode.dark,
    };
  }

  ThemeSettings copyWith({
    CassetteThemeMode? mode,
    Color? accent,
    bool? soundsEnabled,
    bool? reduceMotion,
  }) {
    return ThemeSettings(
      mode: mode ?? this.mode,
      accent: accent ?? this.accent,
      soundsEnabled: soundsEnabled ?? this.soundsEnabled,
      reduceMotion: reduceMotion ?? this.reduceMotion,
    );
  }
}

class ThemeSettingsNotifier extends Notifier<ThemeSettings> {
  @override
  ThemeSettings build() => const ThemeSettings();

  void setMode(CassetteThemeMode mode) {
    state = state.copyWith(mode: mode);
  }

  void setAccent(Color accent) {
    state = state.copyWith(accent: accent);
  }

  void setSoundsEnabled(bool enabled) {
    state = state.copyWith(soundsEnabled: enabled);
  }

  void setReduceMotion(bool reduce) {
    state = state.copyWith(reduceMotion: reduce);
  }
}

final themeSettingsProvider =
    NotifierProvider<ThemeSettingsNotifier, ThemeSettings>(
      ThemeSettingsNotifier.new,
    );
