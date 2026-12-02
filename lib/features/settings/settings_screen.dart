import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../core/engine/download_engine_provider.dart';
import '../../core/security/app_lock.dart';
import '../../core/storage/storage_paths.dart';
import '../lock/lock_provider.dart';
import '../../core/theme/theme_settings.dart';
import '../../widgets/accent_picker.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/section_header.dart';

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
                subtitle: const Text('Stops the reels from spinning'),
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
              return SwitchListTile(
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
                    await ref.read(lockProvider.notifier).refresh();
                  }
                },
                title: const Text('App lock (PIN)'),
                subtitle: const Text('Require a PIN to open MediaBrah'),
                secondary: Icon(Icons.lock_outline_rounded, color: c.inkMuted),
              );
            },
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
                leading: Icon(
                  Icons.cleaning_services_outlined,
                  color: c.inkMuted,
                ),
                title: const Text('Clear library data'),
                subtitle: const Text(
                  'Removes the saved library index (files stay)',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final dir = StoragePaths.appDataDirSync();
                  for (final name in [
                    'library.json',
                    'playlists.json',
                    'history.json',
                  ]) {
                    final f = File('${dir.path}/$name');
                    if (f.existsSync()) f.deleteSync();
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Library index cleared.')),
                  );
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
                value: 'v1.0.0 · Step 1',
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
