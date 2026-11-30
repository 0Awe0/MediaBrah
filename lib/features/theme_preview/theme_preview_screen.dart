import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/cassette_colors.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../core/theme/theme_settings.dart';

/// A temporary kitchen-sink page used to validate the design tokens before
/// the navigation shell lands. It is replaced in the next commit.
class ThemePreviewScreen extends ConsumerWidget {
  const ThemePreviewScreen({super.key});

  static const _modes = CassetteThemeMode.values;

  void _cycleMode(WidgetRef ref, CassetteThemeMode current) {
    final next = _modes[(_modes.indexOf(current) + 1) % _modes.length];
    ref.read(themeSettingsProvider.notifier).setMode(next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.cassette;
    final settings = ref.watch(themeSettingsProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                CassetteSpace.lg,
                CassetteSpace.md,
                CassetteSpace.lg,
                CassetteSpace.xxl,
              ),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'MediaBrah',
                        style: text.displaySmall?.copyWith(
                          color: c.ink,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Theme: ${settings.mode.name}',
                      onPressed: () => _cycleMode(ref, settings.mode),
                      icon: Icon(switch (settings.mode) {
                        CassetteThemeMode.system => Icons.brightness_auto,
                        CassetteThemeMode.light => Icons.light_mode,
                        CassetteThemeMode.dark => Icons.dark_mode,
                        CassetteThemeMode.amoled => Icons.contrast,
                      }),
                    ),
                  ],
                ),
                Text(
                  'DESIGN TOKENS · STEP 1',
                  style: CassetteTypography.tapeLabel(color: c.inkMuted),
                ),
                const SizedBox(height: CassetteSpace.lg),
                _SpeechBubble(colors: c, text: "Paste a link, I'll tape it!"),
                const SizedBox(height: CassetteSpace.md),
                _PasteBar(colors: c),
                const SizedBox(height: CassetteSpace.md),
                _RecordingCard(colors: c),
                const SizedBox(height: CassetteSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: _LabelTile(
                        colors: c,
                        tile: c.mustard,
                        icon: Icons.music_note_rounded,
                        title: 'Lo-fi study beats',
                        meta: 'MP3 · 3:40',
                      ),
                    ),
                    const SizedBox(width: CassetteSpace.sm),
                    Expanded(
                      child: _LabelTile(
                        colors: c,
                        tile: c.teal,
                        icon: Icons.videocam_rounded,
                        title: 'Cooking vlog 12',
                        meta: 'MP4 · 720p',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: CassetteSpace.xl),
                _SectionTitle(colors: c, label: 'PALETTE'),
                const SizedBox(height: CassetteSpace.sm),
                Wrap(
                  spacing: CassetteSpace.sm,
                  runSpacing: CassetteSpace.sm,
                  children: [
                    _Swatch(colors: c, color: c.background, name: 'BEIGE'),
                    _Swatch(colors: c, color: c.surface, name: 'CREAM'),
                    _Swatch(colors: c, color: c.outline, name: 'BROWN'),
                    _Swatch(colors: c, color: c.accent, name: 'CORAL'),
                    _Swatch(colors: c, color: c.mustard, name: 'MUSTARD'),
                    _Swatch(colors: c, color: c.teal, name: 'TEAL'),
                  ],
                ),
                const SizedBox(height: CassetteSpace.xl),
                _SectionTitle(colors: c, label: 'TYPE SCALE'),
                const SizedBox(height: CassetteSpace.sm),
                _TypeSample(
                  colors: c,
                  label: 'DISPLAY / NUNITO 800',
                  style: text.displaySmall,
                  sample: 'Tape\'s ready!',
                ),
                _TypeSample(
                  colors: c,
                  label: 'TITLE / NUNITO 700',
                  style: text.titleLarge,
                  sample: 'Sunset drive mix',
                ),
                _TypeSample(
                  colors: c,
                  label: 'BODY / NUNITO 400',
                  style: text.bodyMedium,
                  sample: 'Your downloads land here, sorted and ready to play.',
                ),
                _TypeSample(
                  colors: c,
                  label: 'MONO / SPACE MONO',
                  style: CassetteTypography.monoStyle(size: 13, color: c.ink),
                  sample: 'MP3 320 · 03:40 · 8.4 MB',
                ),
                const SizedBox(height: CassetteSpace.xl),
                _SectionTitle(colors: c, label: 'CONTROLS'),
                const SizedBox(height: CassetteSpace.sm),
                Wrap(
                  spacing: CassetteSpace.sm,
                  runSpacing: CassetteSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Tape it'),
                    ),
                    OutlinedButton(
                      onPressed: () {},
                      child: const Text('Pick format'),
                    ),
                    TextButton(onPressed: () {}, child: const Text('Cancel')),
                    Chip(
                      avatar: Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: c.teal,
                      ),
                      label: const Text('Wi-Fi only'),
                    ),
                  ],
                ),
                const SizedBox(height: CassetteSpace.lg),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: settings.soundsEnabled,
                  onChanged: (value) => ref
                      .read(themeSettingsProvider.notifier)
                      .setSoundsEnabled(value),
                  title: const Text('Cassette click sounds'),
                  subtitle: const Text('Soft clicks on play and download'),
                  secondary: Icon(Icons.volume_up_rounded, color: c.inkMuted),
                ),
                const SizedBox(height: CassetteSpace.xl),
                _SectionTitle(colors: c, label: 'ACCENT'),
                const SizedBox(height: CassetteSpace.sm),
                Wrap(
                  spacing: CassetteSpace.sm,
                  children: [
                    for (final accent in CassettePalette.accentPresets)
                      _AccentDot(
                        color: accent,
                        selected:
                            accent.toARGB32() == settings.accent.toARGB32(),
                        outline: c.outline,
                        onTap: () => ref
                            .read(themeSettingsProvider.notifier)
                            .setAccent(accent),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.colors, required this.label});

  final CassetteColors colors;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: CassetteTypography.tapeLabel(color: colors.inkMuted),
        ),
        const SizedBox(width: CassetteSpace.sm),
        Expanded(
          child: Container(
            height: CassetteStroke.hairline,
            color: colors.outline.withValues(alpha: 0.25),
          ),
        ),
      ],
    );
  }
}

class _SpeechBubble extends StatelessWidget {
  const _SpeechBubble({required this.colors, required this.text});

  final CassetteColors colors;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _MiniMascot(colors: colors),
        const SizedBox(width: CassetteSpace.sm),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: CassetteSpace.md,
              vertical: CassetteSpace.sm,
            ),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border.all(
                color: colors.outline,
                width: CassetteStroke.regular,
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(CassetteRadii.lg),
                topRight: Radius.circular(CassetteRadii.lg),
                bottomRight: Radius.circular(CassetteRadii.lg),
                bottomLeft: Radius.circular(CassetteRadii.xs / 2),
              ),
            ),
            child: Text(text, style: Theme.of(context).textTheme.titleSmall),
          ),
        ),
      ],
    );
  }
}

class _MiniMascot extends StatelessWidget {
  const _MiniMascot({required this.colors});

  final CassetteColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: colors.accentBright,
        borderRadius: BorderRadius.circular(CassetteRadii.md),
        border: Border.all(
          color: colors.outline,
          width: CassetteStroke.regular,
        ),
      ),
      child: CustomPaint(painter: _MiniMascotPainter(colors)),
    );
  }
}

class _MiniMascotPainter extends CustomPainter {
  const _MiniMascotPainter(this.colors);

  final CassetteColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = colors.outline;
    final center = Offset(size.width / 2, size.height * 0.56);
    final face = Paint()..color = colors.creamWhite;

    canvas.drawCircle(center, size.width * 0.32, face);

    final band = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: size.width * 0.34),
      3.34,
      2.75,
      false,
      band,
    );

    final cup = Paint()..color = ink;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.11, size.height * 0.42, 5, 12),
        const Radius.circular(3),
      ),
      cup,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.78, size.height * 0.42, 5, 12),
        const Radius.circular(3),
      ),
      cup,
    );

    final eye = Paint()..color = ink;
    canvas.drawCircle(
      Offset(center.dx - size.width * 0.09, center.dy),
      1.6,
      eye,
    );
    canvas.drawCircle(
      Offset(center.dx + size.width * 0.09, center.dy),
      1.6,
      eye,
    );

    final smile = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + size.height * 0.06),
        width: size.width * 0.16,
        height: size.height * 0.12,
      ),
      0.2,
      2.7,
      false,
      smile,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniMascotPainter oldDelegate) {
    return oldDelegate.colors != colors;
  }
}

class _PasteBar extends StatelessWidget {
  const _PasteBar({required this.colors});

  final CassetteColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(CassetteSpace.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(CassetteRadii.lg),
        border: Border.all(
          color: colors.outline,
          width: CassetteStroke.regular,
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: CassetteSpace.xs),
          Icon(Icons.link_rounded, size: 18, color: colors.inkMuted),
          const SizedBox(width: CassetteSpace.sm),
          Expanded(
            child: Text(
              'youtube.com/watch...',
              style: CassetteTypography.monoStyle(
                size: 12,
                color: colors.inkMuted,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: CassetteSpace.md,
              vertical: CassetteSpace.sm,
            ),
            decoration: BoxDecoration(
              color: colors.accent,
              borderRadius: BorderRadius.circular(CassetteRadii.sm),
            ),
            child: Text(
              'Get',
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: colors.onAccent),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecordingCard extends StatelessWidget {
  const _RecordingCard({required this.colors});

  final CassetteColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(CassetteSpace.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(CassetteRadii.lg),
        border: Border.all(
          color: colors.outline,
          width: CassetteStroke.regular,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _Reel(colors: colors),
              const SizedBox(width: CassetteSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sunset drive mix',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      'Taping... 68% · MP3 320',
                      style: CassetteTypography.monoStyle(
                        size: 11,
                        color: colors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              _Reel(colors: colors),
            ],
          ),
          const SizedBox(height: CassetteSpace.sm),
          _TapeProgress(colors: colors, value: 0.68),
        ],
      ),
    );
  }
}

class _Reel extends StatelessWidget {
  const _Reel({required this.colors});

  final CassetteColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.surface,
        border: Border.all(color: colors.mustard, width: CassetteStroke.thick),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 16,
        height: 4,
        decoration: BoxDecoration(
          color: colors.outline,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _TapeProgress extends StatelessWidget {
  const _TapeProgress({required this.colors, required this.value});

  final CassetteColors colors;
  final double value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Download progress',
      value: '${(value * 100).round()} percent',
      child: Container(
        width: double.infinity,
        height: 12,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(CassetteRadii.xs),
          border: Border.all(
            color: colors.outline,
            width: CassetteStroke.regular,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(CassetteRadii.xs),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: value.clamp(0, 1),
            child: ColoredBox(color: colors.accent),
          ),
        ),
      ),
    );
  }
}

class _LabelTile extends StatelessWidget {
  const _LabelTile({
    required this.colors,
    required this.tile,
    required this.icon,
    required this.title,
    required this.meta,
  });

  final CassetteColors colors;
  final Color tile;
  final IconData icon;
  final String title;
  final String meta;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(CassetteSpace.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(CassetteRadii.sm),
        border: Border.all(
          color: colors.outline,
          width: CassetteStroke.regular,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: CassetteSizes.labelTile,
            height: CassetteSizes.labelTile,
            decoration: BoxDecoration(
              color: tile,
              borderRadius: BorderRadius.circular(CassetteRadii.xs),
              border: Border.all(
                color: colors.outline,
                width: CassetteStroke.regular,
              ),
            ),
            child: Icon(icon, size: 18, color: colors.tapeWindow),
          ),
          const SizedBox(width: CassetteSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  meta,
                  style: CassetteTypography.monoStyle(
                    size: 10,
                    color: colors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.colors,
    required this.color,
    required this.name,
  });

  final CassetteColors colors;
  final Color color;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 76,
          height: 48,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(CassetteRadii.sm),
            border: Border.all(
              color: colors.outline,
              width: CassetteStroke.regular,
            ),
          ),
        ),
        const SizedBox(height: CassetteSpace.xxs),
        Text(
          name,
          style: CassetteTypography.monoStyle(
            size: 9,
            color: colors.inkMuted,
            letterSpacing: 0.6,
          ),
        ),
      ],
    );
  }
}

class _TypeSample extends StatelessWidget {
  const _TypeSample({
    required this.colors,
    required this.label,
    required this.style,
    required this.sample,
  });

  final CassetteColors colors;
  final String label;
  final TextStyle? style;
  final String sample;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: CassetteSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: CassetteTypography.monoStyle(
              size: 9,
              color: colors.inkMuted,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: CassetteSpace.xxs),
          Text(sample, style: style?.copyWith(color: colors.ink)),
        ],
      ),
    );
  }
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({
    required this.color,
    required this.selected,
    required this.outline,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final Color outline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: 'Accent colour',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? outline : Colors.transparent,
              width: CassetteStroke.regular,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}
