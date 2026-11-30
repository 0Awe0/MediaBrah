import 'dart:convert';
import 'dart:io';

import 'download_engine.dart';
import 'engine_paths.dart';
import 'media_metadata.dart';

/// Runs [arguments] and returns the process result. Injected in tests so the
/// engine can be exercised without shipping the binary.
typedef EngineProcessRunner = Future<ProcessResult> Function(
  List<String> arguments,
);

/// Windows implementation: spawns the bundled `yt-dlp.exe`.
class YtDlpEngine implements DownloadEngine {
  YtDlpEngine({
    required this.executablePath,
    this.ffmpegPath,
    EngineProcessRunner? runner,
  }) : _runner =
           runner ??
           ((arguments) => Process.run(
             executablePath,
             arguments,
             stdoutEncoding: utf8,
             stderrEncoding: utf8,
             runInShell: false,
           ));

  /// Uses the binaries that ship next to the app executable.
  factory YtDlpEngine.bundled() {
    return YtDlpEngine(
      executablePath: EnginePaths.ytDlpPath,
      ffmpegPath: EnginePaths.hasFfmpeg ? EnginePaths.ffmpegPath : null,
    );
  }

  final String executablePath;
  final String? ffmpegPath;
  final EngineProcessRunner _runner;

  @override
  Future<String> version() async {
    final result = await _runner(const ['--version']);
    if (result.exitCode != 0) {
      throw EngineException(
        'The yt-dlp engine did not answer.',
        details: _tail(result.stderr),
      );
    }
    return result.stdout.toString().trim();
  }

  @override
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false}) async {
    final arguments = <String>[
      '--dump-single-json',
      '--no-warnings',
      '--ignore-config',
      '--no-colors',
      if (ffmpegPath != null) ...['--ffmpeg-location', ffmpegPath!],
      if (!playlist) '--no-playlist',
      url.toString(),
    ];

    final result = await _runner(arguments);
    if (result.exitCode != 0) {
      throw EngineException(
        'Could not read that link. Is it public and still online?',
        details: _tail(result.stderr),
      );
    }

    final stdout = result.stdout.toString().trim();
    if (stdout.isEmpty) {
      throw const EngineException('The engine returned no information.');
    }

    try {
      final decoded = jsonDecode(stdout);
      if (decoded is! Map) {
        throw const FormatException('Expected a JSON object.');
      }
      return MediaMetadata.fromJson(
        decoded.cast<String, dynamic>(),
        fallbackUrl: url,
      );
    } on FormatException catch (error) {
      throw EngineException(
        'The engine sent something I could not read.',
        details: error.message,
      );
    }
  }

  static String? _tail(Object? stderr, {int maxLines = 6}) {
    final text = stderr?.toString().trim();
    if (text == null || text.isEmpty) return null;
    final lines = const LineSplitter().convert(text);
    if (lines.length <= maxLines) return text;
    return lines.sublist(lines.length - maxLines).join('\n');
  }
}
