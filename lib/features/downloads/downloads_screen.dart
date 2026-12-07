import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/section_header.dart';
import 'download_flow.dart';
import 'download_queue.dart';
import 'download_task.dart';
import 'download_task_tile.dart';

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.cassette;
    final state = ref.watch(downloadQueueProvider);
    final queue = ref.read(downloadQueueProvider.notifier);

    final active = state.tasks
        .where((task) => !task.isFinished)
        .toList(growable: false);
    final finished = state.tasks
        .where((task) => task.isFinished)
        .toList(growable: false)
        .reversed
        .toList(growable: false);
    final hasWork = state.tasks.any((task) => task.isRunning || task.isQueued);

    return PageLayout(
      children: [
        PageHeader(
          title: 'Downloads',
          subtitle: _subtitle(state),
          trailing: IconButton(
            tooltip: 'Paste a link',
            onPressed: () => _paste(context, ref),
            style: IconButton.styleFrom(
              backgroundColor: c.accent,
              foregroundColor: c.onAccent,
              side: BorderSide(color: c.outline, width: CassetteStroke.regular),
            ),
            icon: const Icon(Icons.add_link_rounded),
          ),
        ),
        if (state.tasks.isNotEmpty) ...[
          const SizedBox(height: CassetteSpace.lg),
          CassettePanel(
            child: Wrap(
              spacing: CassetteSpace.sm,
              runSpacing: CassetteSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: state.isPaused
                      ? queue.resumeAll
                      : (hasWork ? queue.pauseAll : null),
                  icon: Icon(
                    state.isPaused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    size: 18,
                  ),
                  label: Text(state.isPaused ? 'Resume all' : 'Pause all'),
                ),
                _ParallelControl(
                  value: state.maxConcurrent,
                  onChanged: queue.setMaxConcurrent,
                ),
                if (state.completedCount > 0)
                  TextButton.icon(
                    onPressed: queue.clearCompleted,
                    icon: const Icon(
                      Icons.cleaning_services_outlined,
                      size: 17,
                    ),
                    label: const Text('Clear finished'),
                  ),
              ],
            ),
          ),
        ],
        if (state.isPaused) ...[
          const SizedBox(height: CassetteSpace.md),
          _Banner(
            icon: Icons.pause_circle_outline_rounded,
            color: c.mustard,
            text: 'Queue paused. Your partial tapes are safe.',
          ),
        ],
        if (state.isBlockedByNetwork) ...[
          const SizedBox(height: CassetteSpace.md),
          _Banner(
            icon: Icons.wifi_off_rounded,
            color: c.mustard,
            text: 'Waiting for Wi-Fi — the queue will start on its own.',
          ),
        ],
        const SizedBox(height: CassetteSpace.xl),
        if (active.isEmpty && finished.isEmpty)
          EmptyStateCard(
            icon: Icons.download_rounded,
            title: 'No tapes recording',
            message:
                'Paste a link and the reels start spinning. Queue as many as '
                'you like — MediaBrah records them in order.',
            actionLabel: 'Paste a link',
            actionIcon: Icons.add_link_rounded,
            onAction: () => _paste(context, ref),
            iconColor: c.accent,
          )
        else ...[
          if (active.isNotEmpty) ...[
            SectionHeader(label: _activeLabel(active)),
            const SizedBox(height: CassetteSpace.md),
            for (var i = 0; i < active.length; i++) ...[
              if (i > 0) const SizedBox(height: CassetteSpace.sm),
              DownloadTaskTile(task: active[i]),
            ],
          ],
          if (active.isNotEmpty && finished.isNotEmpty)
            const SizedBox(height: CassetteSpace.xl),
          if (finished.isNotEmpty) ...[
            SectionHeader(label: 'Finished'),
            const SizedBox(height: CassetteSpace.md),
            for (var i = 0; i < finished.length; i++) ...[
              if (i > 0) const SizedBox(height: CassetteSpace.sm),
              DownloadTaskTile(task: finished[i]),
            ],
          ],
        ],
        const SizedBox(height: CassetteSpace.xxl),
      ],
    );
  }

  static String _subtitle(DownloadQueueState state) {
    if (state.isPaused) return 'Queue · paused';
    if (state.youtubeCoolingDown) return 'Queue · YouTube rate limit cooldown';
    final running = state.runningCount;
    if (running == 0) {
      return state.queuedCount > 0
          ? 'Queue · ${state.queuedCount} waiting'
          : 'Queue · idle';
    }
    return 'Queue · $running recording';
  }

  static String _activeLabel(List<DownloadTask> active) {
    if (active.length == 1) return 'On the deck';
    return 'On the deck · ${active.length}';
  }

  Future<void> _paste(BuildContext context, WidgetRef ref) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!context.mounted) return;
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clipboard is empty, brah.')),
      );
      return;
    }
    await inspectAndDownload(context, ref, text);
  }
}

class _ParallelControl extends StatelessWidget {
  const _ParallelControl({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: CassetteSpace.xs),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(CassetteRadii.md),
        border: Border.all(color: c.outline, width: CassetteStroke.regular),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: CassetteSpace.sm),
          Text(
            'AT ONCE',
            style: CassetteTypography.tapeLabel(size: 9, color: c.inkMuted),
          ),
          IconButton(
            tooltip: 'Fewer at once',
            onPressed: value > 1 ? () => onChanged(value - 1) : null,
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            icon: const Icon(Icons.remove_rounded),
          ),
          Text(
            '$value',
            style: CassetteTypography.monoStyle(
              size: 14,
              weight: FontWeight.w700,
              color: c.ink,
            ),
          ),
          IconButton(
            tooltip: 'More at once',
            onPressed: value < 5 ? () => onChanged(value + 1) : null,
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: CassetteSpace.md,
        vertical: CassetteSpace.sm,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(CassetteRadii.sm),
        border: Border.all(color: c.outline, width: CassetteStroke.regular),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: c.ink),
          const SizedBox(width: CassetteSpace.sm),
          Expanded(
            child: Text(
              text,
              style: CassetteTypography.monoStyle(size: 10.5, color: c.ink),
            ),
          ),
        ],
      ),
    );
  }
}
