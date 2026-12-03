import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cassette_colors.dart';
import '../settings/ui_preferences.dart';

/// User-facing appearance choices, restored when the app starts.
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
  ThemeSettings build() {
    final saved = UiPreferences().read('theme');
    return ThemeSettings(
      mode:
          CassetteThemeMode.values
              .where((v) => v.name == saved['mode'])
              .firstOrNull ??
          CassetteThemeMode.system,
      accent: saved['accent'] is int
          ? Color(saved['accent'] as int)
          : CassettePalette.coral,
      soundsEnabled: saved['soundsEnabled'] as bool? ?? true,
      reduceMotion: saved['reduceMotion'] as bool? ?? false,
    );
  }

  void _save() => UiPreferences().write('theme', {
    'mode': state.mode.name,
    'accent': state.accent.toARGB32(),
    'soundsEnabled': state.soundsEnabled,
    'reduceMotion': state.reduceMotion,
  });

  void setMode(CassetteThemeMode mode) {
    state = state.copyWith(mode: mode);
    _save();
  }

  void setAccent(Color accent) {
    state = state.copyWith(accent: accent);
    _save();
  }

  void setSoundsEnabled(bool enabled) {
    state = state.copyWith(soundsEnabled: enabled);
    _save();
  }

  void setReduceMotion(bool reduce) {
    state = state.copyWith(reduceMotion: reduce);
    _save();
  }
}

final themeSettingsProvider =
    NotifierProvider<ThemeSettingsNotifier, ThemeSettings>(
      ThemeSettingsNotifier.new,
    );
