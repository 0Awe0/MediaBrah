import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'download_engine.dart';
import 'yt_dlp_engine.dart';

Future<YtDlpEngine> prepareAndroidYtDlp() async {
  final Map<String, String>? paths;
  try {
    paths = await const MethodChannel('mediabrah/native')
        .invokeMapMethod<String, String>('prepareDownloader');
  } on PlatformException catch (error) {
    throw EngineException(
      'Could not initialize the Android download engine.',
      details: error.message,
    );
  }
  if (paths == null) {
    throw const EngineException('The Android download engine is unavailable.');
  }
  final environment = {
    for (final name in [
      'PYTHONHOME',
      'PYTHONPATH',
      'SSL_CERT_FILE',
      'LD_LIBRARY_PATH',
      'PATH',
      'TMPDIR',
    ])
      name: paths[name]!,
  };
  final python = paths['python']!;
  final script = paths['script']!;
  final commonArguments = [script, '--no-cache-dir', '--socket-timeout', '15'];
  return YtDlpEngine(
    executablePath: python,
    ffmpegPath: paths['ffmpeg'],
    paceYouTubeRequests: false,
    reuseYouTubeInspection: true,
    jsRuntimeArguments: ['--js-runtimes', 'quickjs:${paths['quickjs']}'],
    runner: (arguments) => Process.run(
      python,
      [...commonArguments, ...arguments],
      environment: environment,
      includeParentEnvironment: false,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ),
    // yt-dlp can spawn FFmpeg. A separate process group lets Pause/Cancel
    // stop the whole job instead of leaving a converter running.
    startProcess: (arguments) => Process.start(
      '/system/bin/setsid',
      [python, ...commonArguments, ...arguments],
      environment: environment,
      includeParentEnvironment: false,
    ),
    stopProcess: (process) async {
      final result = await Process.run('/system/bin/kill', [
        '-TERM',
        '--',
        '-${process.pid}',
      ]);
      if (result.exitCode != 0) process.kill();
    },
  );
}
