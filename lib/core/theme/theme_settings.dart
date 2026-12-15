import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cassette_colors.dart';
import '../settings/ui_preferences.dart';

/// User-facing appearance choices, restored when the app starts.
enum CassetteThemeMode { system, light, dark, amoled }

/// Scales every type style built into the cassette theme.
enum CassetteTextSize { compact, standard, large, extraLarge }

extension CassetteTextSizeLabels on CassetteTextSize {
  String get label => switch (this) {
    CassetteTextSize.compact => 'Small',
    CassetteTextSize.standard => 'Default',
    CassetteTextSize.large => 'Large',
    CassetteTextSize.extraLarge => 'Extra large',
  };

  /// Multiplier applied on top of the system font scale, so OS accessibility
  /// settings still work.
  double get factor => switch (this) {
    CassetteTextSize.compact => 0.9,
    CassetteTextSize.standard => 1,
    CassetteTextSize.large => 1.12,
    CassetteTextSize.extraLarge => 1.24,
  };
}

/// How tightly controls pack together.
enum CassetteDensity { comfortable, compact }

extension CassetteDensityStyle on CassetteDensity {
  String get label => switch (this) {
    CassetteDensity.comfortable => 'Comfortable',
    CassetteDensity.compact => 'Compact',
  };

  VisualDensity get visualDensity => switch (this) {
    CassetteDensity.comfortable => VisualDensity.standard,
    CassetteDensity.compact => VisualDensity.compact,
  };
}

@immutable
class ThemeSettings {
  const ThemeSettings({
    this.mode = CassetteThemeMode.system,
    this.accent = CassettePalette.coral,
    this.soundsEnabled = true,
    this.reduceMotion = false,
    this.textSize = CassetteTextSize.standard,
    this.density = CassetteDensity.comfortable,
  });

  final CassetteThemeMode mode;
  final Color accent;
  final bool soundsEnabled;
  final bool reduceMotion;
  final CassetteTextSize textSize;
  final CassetteDensity density;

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
    CassetteTextSize? textSize,
    CassetteDensity? density,
  }) {
    return ThemeSettings(
      mode: mode ?? this.mode,
      accent: accent ?? this.accent,
      soundsEnabled: soundsEnabled ?? this.soundsEnabled,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      textSize: textSize ?? this.textSize,
      density: density ?? this.density,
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
      textSize:
          CassetteTextSize.values
              .where((v) => v.name == saved['textSize'])
              .firstOrNull ??
          CassetteTextSize.standard,
      density:
          CassetteDensity.values
              .where((v) => v.name == saved['density'])
              .firstOrNull ??
          CassetteDensity.comfortable,
    );
  }

  void _save() => UiPreferences().write('theme', {
    'mode': state.mode.name,
    'accent': state.accent.toARGB32(),
    'soundsEnabled': state.soundsEnabled,
    'reduceMotion': state.reduceMotion,
    'textSize': state.textSize.name,
    'density': state.density.name,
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

  void setTextSize(CassetteTextSize size) {
    state = state.copyWith(textSize: size);
    _save();
  }

  void setDensity(CassetteDensity density) {
    state = state.copyWith(density: density);
    _save();
  }
}

final themeSettingsProvider =
    NotifierProvider<ThemeSettingsNotifier, ThemeSettings>(
      ThemeSettingsNotifier.new,
    );
