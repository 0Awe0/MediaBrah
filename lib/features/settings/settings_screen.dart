import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../core/engine/download_engine_provider.dart';
import '../../core/security/app_lock.dart';
import '../../core/security/biometrics.dart';
import '../../core/settings/app_preferences.dart';
import '../../core/storage/storage_paths.dart';
import '../../core/storage/storage_usage.dart';
import '../../core/util/app_version.dart';
import '../../core/util/formatters.dart';
import '../downloads/download_queue.dart';
import '../library/library_provider.dart';
import '../library/media_deletion.dart';
import '../library/vault_unlock_dialog.dart';
import '../playlists/playlist_provider.dart';
import '../lock/lock_provider.dart';
import '../../core/theme/theme_settings.dart';
import '../../widgets/accent_picker.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/section_header.dart';
import 'convert_dialog.dart';
import 'download_folder_dialog.dart';

final _storageUsageProvider = FutureProvider.autoDispose((ref) {
  final items = ref.watch(libraryProvider.select((state) => state.items));
  return compute(measureLibraryUsage, items);
});

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const _legalNotice =
      'MediaBrah is for personal use with content you own, have permission to '
      'download, or that is Creative Commons / public domain.\n\n'
      'You are responsible for complying with each site\'s terms and your local '
      'copyright law. MediaBrah does not circumvent DRM-protected content.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.cassette;
    final settings = ref.watch(themeSettingsProvider);
    final notifier = ref.read(themeSettingsProvider.notifier);
    final prefs = ref.watch(appPreferencesProvider);
    final downloadDirectory = ref.watch(
      downloadQueueProvider.select((state) => state.downloadDirectory),
    );
    final storageUsage = ref.watch(_storageUsageProvider);
    final usage = storageUsage.value;
    Future<void> savePreference(Future<void> Function() save) async {
      try {
        await save();
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not save that setting.')),
          );
        }
      }
    }

    return PageLayout(
      maxWidth: 820,
      children: [
        const PageHeader(title: 'Settings', subtitle: 'Tune the deck'),
        const SizedBox(height: CassetteSpace.lg),
        const SectionHeader(label: 'Appearance'),
        const SizedBox(height: CassetteSpace.md),
        CassettePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SettingLead(
                icon: Icons.palette_outlined,
                title: 'Theme',
                subtitle: 'System, light, dark or AMOLED',
                iconColor: c.mustard,
              ),
              const SizedBox(height: CassetteSpace.md),
              Wrap(
                spacing: CassetteSpace.sm,
                runSpacing: CassetteSpace.sm,
                children: [
                  for (final mode in CassetteThemeMode.values)
                    ChoiceChip(
                      label: Text(_modeLabel(mode).toUpperCase()),
                      selected: settings.mode == mode,
                      onSelected: (_) => notifier.setMode(mode),
                    ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: CassetteSpace.md),
                child: Divider(height: 1),
              ),
              _SettingLead(
                icon: Icons.color_lens_outlined,
                title: 'Accent colour',
                subtitle: 'Used for buttons, pills and progress',
                iconColor: c.teal,
              ),
              const SizedBox(height: CassetteSpace.md),
              AccentPicker(
                selected: settings.accent,
                onSelected: notifier.setAccent,
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: CassetteSpace.md),
                child: Divider(height: 1),
              ),
              _SettingLead(
                icon: Icons.format_size_rounded,
                title: 'Text size',
                subtitle: 'Scales labels and body copy',
                iconColor: c.blush,
              ),
              const SizedBox(height: CassetteSpace.md),
              Wrap(
                spacing: CassetteSpace.sm,
                runSpacing: CassetteSpace.sm,
                children: [
                  for (final size in CassetteTextSize.values)
                    ChoiceChip(
                      label: Text(size.label.toUpperCase()),
                      selected: settings.textSize == size,
                      onSelected: (_) => notifier.setTextSize(size),
                    ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: CassetteSpace.md),
                child: Divider(height: 1),
              ),
              _SettingLead(
                icon: Icons.space_bar_rounded,
                title: 'Layout density',
                subtitle: 'Compact fits more tapes on screen',
                iconColor: c.teal,
              ),
              const SizedBox(height: CassetteSpace.md),
              Wrap(
                spacing: CassetteSpace.sm,
                runSpacing: CassetteSpace.sm,
                children: [
                  for (final density in CassetteDensity.values)
                    ChoiceChip(
                      label: Text(density.label.toUpperCase()),
                      selected: settings.density == density,
                      onSelected: (_) => notifier.setDensity(density),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: CassetteSpace.xl),
        const SectionHeader(label: 'Sounds & motion'),
        const SizedBox(height: CassetteSpace.md),
        CassettePanel(
          padding: const EdgeInsets.symmetric(horizontal: CassetteSpace.sm),
          child: Column(
            children: [
              SwitchListTile(
                value: settings.soundsEnabled,
                onChanged: notifier.setSoundsEnabled,
                title: const Text('Cassette click sounds'),
                subtitle: const Text(
                  'Soft clicks on play and download complete',
                ),
                secondary: Icon(Icons.volume_up_outlined, color: c.inkMuted),
              ),
              const Divider(height: 1),
              SwitchListTile(
                value: settings.reduceMotion,
                onChanged: notifier.setReduceMotion,
                title: const Text('Reduce motion'),
                subtitle: const Text(
                  'Stops reel animations and reduces transitions',
                ),
                secondary: Icon(
                  Icons.motion_photos_off_outlined,
                  color: c.inkMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: CassetteSpace.xl),
        const SectionHeader(label: 'Security'),
        const SizedBox(height: CassetteSpace.md),
        CassettePanel(
          padding: const EdgeInsets.symmetric(horizontal: CassetteSpace.sm),
          child: Consumer(
            builder: (context, ref, _) {
              final lock = ref.watch(lockProvider);
              final prefs = ref.watch(appPreferencesProvider);
              final messenger = ScaffoldMessenger.of(context);
              return Column(
                children: [
                  SwitchListTile(
                    value: lock.enabled,
                    onChanged: (value) async {
                      if (value) {
                        final pin = await _promptPin(context);
                        if (pin != null && pin.isNotEmpty) {
                          await AppLock.instance.setPin(pin);
                          await ref.read(lockProvider.notifier).refresh();
                        }
                      } else {
                        await AppLock.instance.disable();
                        await savePreference(
                          () => ref
                              .read(appPreferencesProvider.notifier)
                              .setBiometricsEnabled(false),
                        );
                        await ref.read(lockProvider.notifier).refresh();
                      }
                    },
                    title: const Text('App lock (PIN)'),
                    subtitle: const Text('Require a PIN to open MediaBrah'),
                    secondary: Icon(
                      Icons.lock_outline_rounded,
                      color: c.inkMuted,
                    ),
                  ),
                  if (lock.enabled) ...[
                    const Divider(height: 1),
                    SwitchListTile(
                      value: prefs.biometricsEnabled,
                      onChanged: (value) async {
                        if (!value) {
                          await savePreference(
                            () => ref
                                .read(appPreferencesProvider.notifier)
                                .setBiometricsEnabled(false),
                          );
                          return;
                        }
                        final available = await Biometrics.isAvailable();
                        if (!available) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'No biometrics available on this device.',
                              ),
                            ),
                          );
                          return;
                        }
                        final ok = await Biometrics.authenticate();
                        if (!ok) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Biometric check cancelled.'),
                            ),
                          );
                          return;
                        }
                        await savePreference(
                          () => ref
                              .read(appPreferencesProvider.notifier)
                              .setBiometricsEnabled(true),
                        );
                      },
                      title: const Text('Biometric unlock'),
                      subtitle: const Text(
                        'Use fingerprint or face as well as PIN',
                      ),
                      secondary: Icon(
                        Icons.fingerprint_rounded,
                        color: c.inkMuted,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        const SizedBox(height: CassetteSpace.xl),
        const SectionHeader(label: 'Storage'),
        const SizedBox(height: CassetteSpace.md),
        CassettePanel(
          padding: const EdgeInsets.symmetric(horizontal: CassetteSpace.sm),
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.folder_rounded, color: c.inkMuted),
                title: const Text('Download folder'),
                subtitle: Text(
                  downloadDirectory ?? 'Choose where tapes land',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final path = await showDownloadFolderDialog(
                    context,
                    current: downloadDirectory,
                  );
                  if (path == null || !context.mounted) return;
                  final target = path.isEmpty ? null : path;
                  await savePreference(
                    () => ref
                        .read(appPreferencesProvider.notifier)
                        .setDownloadDirectory(target),
                  );
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.pie_chart_outline_rounded,
                  color: c.inkMuted,
                ),
                title: Text(
                  usage != null
                      ? '${formatBytes(usage.totalBytes)} used'
                      : storageUsage.hasError
                      ? 'Storage usage unavailable'
                      : 'Checking storage…',
                ),
                subtitle: usage == null
                    ? null
                    : Text(
                        usage.missingCount > 0
                            ? '${usage.fileCount} files · ${usage.missingCount} missing'
                            : '${usage.fileCount} files in your library',
                      ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, color: c.inkMuted),
                title: const Text('Removed files'),
                subtitle: const Text(
                  'Review files removed from the library but still on this device.',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  // Older ignored paths do not say which files were private.
                  if (AppLock.instance.isEnabledSync() &&
                      !ref.read(libraryProvider).vaultUnlocked &&
                      !await showVaultUnlockDialog(context, ref)) {
                    return;
                  }
                  if (!context.mounted) return;
                  Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(
                      builder: (_) => const RemovedFilesScreen(),
                    ),
                  );
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.cleaning_services_outlined,
                  color: c.inkMuted,
                ),
                title: const Text('Auto-clean old tapes'),
                subtitle: Text(autoCleanLabels[prefs.autoCleanDays]!),
                trailing: DropdownButton<int>(
                  value: prefs.autoCleanDays,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final entry in autoCleanLabels.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    savePreference(
                      () => ref
                          .read(appPreferencesProvider.notifier)
                          .setAutoCleanDays(value),
                    );
                  },
                ),
              ),
              if (prefs.autoCleanDays > 0)
                SwitchListTile(
                  value: prefs.autoCleanKeepFavorites,
                  onChanged: (value) => savePreference(
                    () => ref
                        .read(appPreferencesProvider.notifier)
                        .setAutoCleanKeepFavorites(value),
                  ),
                  title: const Text('Keep favorites'),
                  subtitle: const Text('Never auto-clean a loved tape'),
                  secondary: Icon(
                    Icons.favorite_border_rounded,
                    color: c.inkMuted,
                  ),
                ),
              ListTile(
                leading: Icon(Icons.auto_delete_outlined, color: c.inkMuted),
                title: const Text('Clean now'),
                subtitle: Text(
                  prefs.autoCleanDays == 0
                      ? 'Pick a window above to enable this'
                      : 'Remove tapes older than ${prefs.autoCleanDays} days',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                enabled: prefs.autoCleanDays > 0,
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final library = ref.read(libraryProvider.notifier);
                  final removed = await library.autoClean(
                    days: prefs.autoCleanDays,
                    keepFavorites: prefs.autoCleanKeepFavorites,
                  );
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        removed == 0
                            ? 'Nothing old enough to clean.'
                            : 'Cleaned $removed ${removed == 1 ? 'tape' : 'tapes'}.',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: CassetteSpace.xl),
        const SectionHeader(label: 'Storage & engine'),
        const SizedBox(height: CassetteSpace.md),
        CassettePanel(
          padding: const EdgeInsets.symmetric(horizontal: CassetteSpace.sm),
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.folder_outlined, color: c.inkMuted),
                title: const Text('Data folder'),
                subtitle: Text(StoragePaths.appDataDirSync().path),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.system_update_alt_rounded,
                  color: c.inkMuted,
                ),
                title: const Text('Update yt-dlp engine'),
                subtitle: const Text('Keep downloads working'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    final engine = ref.read(downloadEngineProvider);
                    final result = await engine.updateEngine();
                    messenger.showSnackBar(SnackBar(content: Text(result)));
                  } catch (e) {
                    messenger.showSnackBar(
                      SnackBar(content: Text('Update failed: $e')),
                    );
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.transform_rounded, color: c.inkMuted),
                title: const Text('Convert a local file'),
                subtitle: const Text('Change format with FFmpeg'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showConvertDialog(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.cleaning_services_outlined,
                  color: c.inkMuted,
                ),
                title: const Text('Clear library data'),
                subtitle: const Text(
                  'Removes the library index and mixtapes (files stay)',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('Clear library data?'),
                      content: const Text(
                        'This removes the saved library index and all '
                        'mixtapes. Downloaded and imported files stay on '
                        'this device.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(true),
                          child: const Text('Clear'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true) return;
                  try {
                    await ref.read(libraryProvider.notifier).clearAll();
                    await ref.read(playlistProvider.notifier).clearAll();
                    final legacyHistory = File(
                      '${StoragePaths.appDataDirSync().path}/history.json',
                    );
                    if (legacyHistory.existsSync()) legacyHistory.deleteSync();
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Library data cleared.')),
                    );
                  } catch (error) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text('Could not clear library data: $error'),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: CassetteSpace.xl),
        const SectionHeader(label: 'About'),
        const SizedBox(height: CassetteSpace.md),
        CassettePanel(
          padding: const EdgeInsets.symmetric(vertical: CassetteSpace.xs),
          child: Column(
            children: [
              const _InfoRow(
                icon: Icons.album_outlined,
                title: 'MediaBrah',
                value: appVersionLabel,
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.shield_outlined, color: c.inkMuted),
                title: const Text('Legal & safety'),
                subtitle: const Text('Personal use, no DRM, no tracking'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _showLegal(context),
              ),
              const Divider(height: 1),
              const _InfoRow(
                icon: Icons.lock_outline_rounded,
                title: 'Local only',
                value: 'No account · no ads · no tracking',
              ),
            ],
          ),
        ),
        const SizedBox(height: CassetteSpace.xl),
        Center(
          child: Text(
            'MADE WITH ♥ AND A LOT OF TAPE',
            style: CassetteTypography.tapeLabel(size: 9, color: c.inkMuted),
          ),
        ),
      ],
    );
  }

  static String _modeLabel(CassetteThemeMode mode) {
    return switch (mode) {
      CassetteThemeMode.system => 'System',
      CassetteThemeMode.light => 'Light',
      CassetteThemeMode.dark => 'Dark',
      CassetteThemeMode.amoled => 'AMOLED',
    };
  }

  static Future<String?> _promptPin(BuildContext context) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Set a PIN'),
        content: TextField(
          controller: controller,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 8,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'PIN (4-8 digits)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showLegal(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Legal & safety'),
        content: const SingleChildScrollView(child: Text(_legalNotice)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }
}

class _SettingLead extends StatelessWidget {
  const _SettingLead({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.iconColor,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: iconColor,
            borderRadius: BorderRadius.circular(CassetteRadii.xs),
            border: Border.all(color: c.outline, width: CassetteStroke.regular),
          ),
          child: Icon(icon, size: 18, color: c.tapeWindow),
        ),
        const SizedBox(width: CassetteSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return ListTile(
      leading: Icon(icon, color: c.inkMuted),
      title: Text(title),
      subtitle: Text(value),
    );
  }
}
