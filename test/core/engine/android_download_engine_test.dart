import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/android_download_engine.dart';
import 'package:mediabrah/core/engine/download_engine.dart';
import 'package:mediabrah/core/engine/download_job.dart';
import 'package:mediabrah/core/engine/download_paths.dart';
import 'package:path/path.dart' as p;

void main() {
  test(
    'unwritable destinations fail before a transfer session starts',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'mediabrah-destination-',
      );
      addTearDown(() => root.delete(recursive: true));
      final path = p.join(root.path, 'unavailable');
      await File(path).create();

      await expectLater(
        AndroidDownloadEngine().startDownload(
          DownloadJob(
            url: Uri.parse('https://example.com/tape.mp3'),
            formatSelector: 'ba',
            outputTemplate: DownloadPaths.outputTemplate(path, playlist: true),
            playlist: true,
          ),
        ),
        throwsA(
          isA<EngineException>().having(
            (error) => error.message,
            'message',
            contains('download folder is unavailable'),
          ),
        ),
      );
    },
  );
}
