import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/engine/download_job.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/features/downloads/download_presets.dart';
import 'package:mediabrah/features/downloads/download_task.dart';
import 'package:mediabrah/features/downloads/download_task_tile.dart';
import 'package:mediabrah/widgets/tape_progress_bar.dart';

void main() {
  for (final compact in [false, true]) {
    testWidgets('download percentage aligns with the bar (compact: $compact)', (
      tester,
    ) async {
      Future<void> showProgress(double fraction) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: CassetteTheme.light(),
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 320,
                    child: DownloadTaskTile(
                      task: DownloadTask(
                        id: 'test',
                        url: Uri.parse('https://example.com/tape.mp4'),
                        title: 'Test tape',
                        preset: DownloadPreset.videoBest,
                        createdAt: DateTime(2026),
                        status: DownloadStatus.running,
                        progress: DownloadProgress(
                          stage: DownloadStage.downloading,
                          fraction: fraction,
                          downloadedBytes: 1024,
                          totalBytes: 2048,
                        ),
                      ),
                      compact: compact,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      final bar = find.byType(TapeProgressBar);
      final percent = find.textContaining(RegExp(r'%'));
      await showProgress(0.09);
      expect(percent, findsOneWidget);
      expect(tester.widget<Text>(percent).data!.trim(), '9%');
      final track = tester.getRect(bar);
      expect(tester.getCenter(percent).dy, closeTo(track.center.dy, 0.01));
      expect(tester.getTopLeft(percent).dx, greaterThan(track.right));

      await showProgress(0.99);
      expect(tester.widget<Text>(percent).data!.trim(), '99%');
      expect(tester.getRect(bar), track);
      expect(tester.widget<TapeProgressBar>(bar).value, 0.99);
      expect(tester.takeException(), isNull);
    });
  }
}
