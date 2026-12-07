import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/cassette_colors.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../core/engine/download_job.dart';
import '../../core/util/formatters.dart';
import '../../widgets/media_thumbnail.dart';
import '../../widgets/spinning_reel.dart';
import '../../widgets/tape_progress_bar.dart';
import 'download_queue.dart';
import 'download_task.dart';

/// One row in the download queue. Shows live progress and the actions that
/// make sense for the current state.
class DownloadTaskTile extends ConsumerWidget {
  const DownloadTaskTile({
    super.key,
    required this.task,
    this.compact = false,
    this.onTap,
  });

  final DownloadTask task;

  /// Slim version for the home screen: no action buttons, smaller padding.
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.cassette;
    final statusColor = _statusColor(task, c);
    final fraction = _fraction(task);

    final content = Padding(
      padding: EdgeInsets.all(
        compact ? CassetteSpace.sm : CassetteSpace.sm + 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MediaThumbnail(
            url: task.thumbnailUrl,
            width: compact ? 44 : 64,
            height: compact ? 44 : 64,
            icon: task.isAudio
                ? Icons.headphones_rounded
                : Icons.movie_outlined,
          ),
          const SizedBox(width: CassetteSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          if (task.isRunning)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: SpinningReel(size: 14, spinning: true),
                            ),
                          Expanded(
                            child: Text(
                              task.title,
                              maxLines: compact ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(width: CassetteSpace.sm),
                      _KindTag(task: task),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  downloadStatusLine(task),
                  maxLines: compact ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: CassetteTypography.monoStyle(
                    size: 10.5,
                    color: statusColor,
                  ),
                ),
                const SizedBox(height: CassetteSpace.sm),
                TapeProgressBar(
                  value: fraction,
                  height: compact ? 6 : 8,
                  fillColor: statusColor,
                  semanticsLabel: 'Download progress for ${task.title}',
                ),
                const SizedBox(height: CassetteSpace.xs),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${task.preset.label.toUpperCase()} · '
                        '${task.isAudio ? 'AUDIO' : 'VIDEO'}',
                        style: CassetteTypography.monoStyle(
                          size: 9,
                          color: c.inkMuted,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    if (task.fraction != null && !task.isFinished)
                      Text(
                        '${(task.fraction! * 100).round()}%',
                        style: CassetteTypography.monoStyle(
                          size: 9,
                          color: c.inkMuted,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (!compact) ...[
            const SizedBox(width: CassetteSpace.xs),
            _TaskActions(task: task),
          ],
        ],
      ),
    );

    return Material(
      color: c.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CassetteRadii.md),
        side: BorderSide(color: c.outline, width: CassetteStroke.regular),
      ),
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

class _TaskActions extends ConsumerWidget {
  const _TaskActions({required this.task});

  final DownloadTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.read(downloadQueueProvider.notifier);
    final c = context.cassette;

    final buttons = <Widget>[];

    if (task.isRunning || task.isQueued) {
      buttons.add(
        _action(
          icon: Icons.pause_rounded,
          tooltip: task.isQueued ? 'Hold this tape' : 'Pause',
          onPressed: () => queue.pause(task.id),
        ),
      );
      buttons.add(
        _action(
          icon: Icons.close_rounded,
          tooltip: 'Cancel',
          color: c.danger,
          onPressed: () => queue.cancel(task.id),
        ),
      );
    } else if (task.isPaused) {
      buttons.add(
        _action(
          icon: Icons.play_arrow_rounded,
          tooltip: 'Resume',
          onPressed: () => queue.resume(task.id),
        ),
      );
      buttons.add(
        _action(
          icon: Icons.close_rounded,
          tooltip: 'Cancel',
          color: c.danger,
          onPressed: () => queue.cancel(task.id),
        ),
      );
    } else if (task.canRetry) {
      buttons.add(
        _action(
          icon: Icons.refresh_rounded,
          tooltip: 'Try again',
          onPressed: () => queue.retry(task.id),
        ),
      );
      buttons.add(
        _action(
          icon: Icons.delete_outline_rounded,
          tooltip: 'Remove',
          color: c.inkMuted,
          onPressed: () => queue.remove(task.id),
        ),
      );
    } else {
      buttons.add(
        _action(
          icon: Icons.replay_rounded,
          tooltip: 'Record this tape again',
          onPressed: () => queue.redownload(task.id),
        ),
      );
      buttons.add(
        _action(
          icon: Icons.delete_outline_rounded,
          tooltip: 'Remove from history',
          color: c.inkMuted,
          onPressed: () => queue.remove(task.id),
        ),
      );
    }

    return Column(mainAxisSize: MainAxisSize.min, children: buttons);
  }

  Widget _action({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    Color? color,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      iconSize: 19,
      color: color,
      icon: Icon(icon),
    );
  }
}

class _KindTag extends StatelessWidget {
  const _KindTag({required this.task});

  final DownloadTask task;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: CassetteSpace.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: task.isAudio ? c.teal : c.mustard,
        borderRadius: BorderRadius.circular(CassetteRadii.pill),
        border: Border.all(color: c.outline, width: CassetteStroke.hairline),
      ),
      child: Text(
        task.isAudio ? 'AUDIO' : 'VIDEO',
        style: CassetteTypography.monoStyle(
          size: 8.5,
          weight: FontWeight.w700,
          color: c.tapeWindow,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// `42% · 3.4 MB / 8.1 MB · 1.2 MB/s · ETA 0:04`, or a state message.
String downloadStatusLine(DownloadTask task) {
  final progress = task.progress;

  return switch (task.status) {
    DownloadStatus.queued => progress.message ?? 'Waiting for a free reel',
    DownloadStatus.running => switch (progress.stage) {
      DownloadStage.starting => progress.message ?? 'Warming up the deck…',
      DownloadStage.processing => progress.message ?? 'Merging and converting…',
      DownloadStage.completed => 'Taping the label…',
      DownloadStage.downloading => [
        if (progress.message != null) progress.message!,
        _downloadingLine(progress),
      ].join(' · '),
    },
    DownloadStatus.paused =>
      task.fraction == null
          ? 'Paused'
          : 'Paused at ${(task.fraction! * 100).round()}%',
    DownloadStatus.completed => progress.message ?? _completedLine(task),
    DownloadStatus.failed => task.error ?? 'The tape snapped. Try again.',
    DownloadStatus.cancelled => 'Cancelled — partial file kept',
  };
}

String _downloadingLine(DownloadProgress progress) {
  final parts = <String>[];

  if (progress.fraction != null) {
    parts.add('${(progress.fraction! * 100).round()}%');
  }
  if (progress.totalBytes != null) {
    parts.add(
      '${formatBytes(progress.downloadedBytes)} / '
      '${formatBytes(progress.totalBytes)}',
    );
  }
  if (progress.speed != null) {
    parts.add('${formatBytes(progress.speed!.round())}/s');
  }
  if (progress.eta != null) {
    parts.add('ETA ${formatDuration(progress.eta)}');
  }

  return parts.isEmpty ? 'Downloading…' : parts.join(' · ');
}

String _completedLine(DownloadTask task) {
  final size = formatBytes(task.progress.totalBytes);
  return size == '—' ? 'Saved to your library' : 'Saved · $size';
}

double _fraction(DownloadTask task) {
  if (task.status == DownloadStatus.completed) return 1;
  if (task.status == DownloadStatus.running &&
      task.progress.stage == DownloadStage.processing) {
    return 1;
  }
  return task.fraction ?? 0;
}

Color _statusColor(DownloadTask task, CassetteColors c) {
  return switch (task.status) {
    DownloadStatus.queued => c.inkMuted,
    DownloadStatus.running => c.accent,
    DownloadStatus.paused => c.mustard,
    DownloadStatus.completed => c.success,
    DownloadStatus.failed => c.danger,
    DownloadStatus.cancelled => c.inkMuted,
  };
}
