import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../links/media_link.dart';
import 'download_engine.dart';
import 'download_extras.dart';
import 'download_job.dart';
import 'engine_paths.dart';
import 'media_metadata.dart';

/// Runs [arguments] and returns the process result. Injected in tests so the
/// engine can be exercised without shipping the binary.
typedef EngineProcessRunner = Future<ProcessResult> Function(
  List<String> arguments,
);

typedef _YouTubeInspection = ({
  MediaMetadata metadata,
  String json,
  DateTime expiresAt,
});

/// Runs yt-dlp for metadata and download jobs.
class YtDlpEngine implements DownloadEngine {
  YtDlpEngine({
    required this.executablePath,
    this.ffmpegPath,
    this.paceYouTubeRequests = true,
    this.reuseYouTubeInspection = false,
    List<String> jsRuntimeArguments = const <String>[],
    EngineProcessRunner? runner,
    Future<Process> Function(List<String>)? startProcess,
    this._stopProcess,
  }) : jsRuntimeArguments = List<String>.unmodifiable(jsRuntimeArguments),
       _startProcess =
           startProcess ??
           ((arguments) => Process.start(executablePath, arguments)),
       _runner =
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
      jsRuntimeArguments: bundledJsRuntimeArguments(),
    );
  }

  final String executablePath;
  final String? ffmpegPath;
  final bool paceYouTubeRequests;
  final bool reuseYouTubeInspection;
  final _inspections = <Uri, _YouTubeInspection>{};
  final _inspectionsInFlight = <Uri, Future<MediaMetadata>>{};

  _YouTubeInspection? _recentInspection(Uri url) {
    final inspection = _inspections[url];
    if (inspection != null && !inspection.expiresAt.isAfter(DateTime.now())) {
      _inspections.remove(url);
      return null;
    }
    return inspection;
  }

  /// Flags that let yt-dlp solve YouTube's JavaScript challenges.
  ///
  /// Newer yt-dlp releases need an external JS runtime for YouTube. Deno is
  /// the only runtime it enables by default; QuickJS ships in the engine
  /// folder and Node is used when it is new enough.
  final List<String> jsRuntimeArguments;

  /// Enables the JS runtimes available on this machine, highest priority first.
  static List<String> bundledJsRuntimeArguments() {
    return <String>[
      if (_nodeIsUsable()) ...const ['--js-runtimes', 'node'],
      if (EnginePaths.hasQuickJs) ...const ['--js-runtimes', 'quickjs'],
    ];
  }

  static bool _nodeIsUsable() {
    final cached = _nodeUsable;
    if (cached != null) return cached;
    var usable = false;
    try {
      final result = Process.runSync('node', const ['--version']);
      final match = RegExp(r'^v(\d+)\.')
          .firstMatch(result.stdout.toString().trim());
      usable =
          result.exitCode == 0 &&
          match != null &&
          int.parse(match.group(1)!) >= 22;
    } on Object {
      usable = false;
    }
    return _nodeUsable = usable;
  }

  static bool? _nodeUsable;
  final EngineProcessRunner _runner;
  final Future<Process> Function(List<String>) _startProcess;
  final Future<void> Function(Process)? _stopProcess;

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
  Future<String> updateEngine() async {
    final result = await _runner(const ['--update']);
    if (result.exitCode != 0) {
      throw EngineException(
        'The engine could not update itself.',
        details: _tail(result.stderr),
      );
    }
    final out = result.stdout.toString().trim();
    return out.isEmpty ? 'Update finished.' : out;
  }

  @override
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false}) async {
    final youtube = MediaLinkParser.isYouTubeHost(url.host);
    final canReuse = reuseYouTubeInspection && youtube && !playlist;
    if (!canReuse) {
      return _fetchMetadata(url, playlist: playlist, youtube: youtube);
    }
    final recent = _recentInspection(url);
    if (recent != null) return recent.metadata;
    return _inspectionsInFlight.putIfAbsent(
      url,
      () => _fetchMetadata(url, playlist: false, youtube: true, cache: true)
          .whenComplete(() {
            _inspectionsInFlight.remove(url);
          }),
    );
  }

  Future<MediaMetadata> _fetchMetadata(
    Uri url, {
    required bool playlist,
    required bool youtube,
    bool cache = false,
  }) async {
    final arguments = <String>[
      '--dump-single-json',
      '--no-warnings',
      '--ignore-config',
      '--no-colors',
      ...jsRuntimeArguments,
      if (paceYouTubeRequests && youtube) ...['--sleep-requests', '1'],
      if (ffmpegPath != null) ...['--ffmpeg-location', ffmpegPath!],
      if (playlist) '--flat-playlist' else '--no-playlist',
      url.toString(),
    ];

    final result = await _runner(arguments);
    if (result.exitCode != 0) {
      final stderr = result.stderr.toString();
      if (youtube && YouTubeBotCheckException.matches(stderr)) {
        throw const YouTubeBotCheckException();
      }
      if (youtube && YouTubeRateLimitException.matches(stderr)) {
        throw const YouTubeRateLimitException();
      }
      throw EngineException(
        (!youtube ? _websiteError(stderr) : null) ??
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
      final metadata = MediaMetadata.fromJson(
        decoded.cast<String, dynamic>(),
        fallbackUrl: url,
      );
      if (cache &&
          !metadata.isLive &&
          metadata.formats.any(
            (format) => format.hasAudio || format.hasVideo,
          )) {
        if (_inspections.length >= 4) {
          _inspections.remove(_inspections.keys.first);
        }
        _inspections[url] = (
          metadata: metadata,
          json: stdout,
          expiresAt: DateTime.now().add(const Duration(seconds: 90)),
        );
      }
      return metadata;
    } catch (error) {
      throw EngineException(
        'The engine sent something I could not read.',
        details: error.toString(),
      );
    }
  }

  @override
  Future<DownloadSession> startDownload(DownloadJob job) async {
    final lookup = job.playlist ? null : _inspectionsInFlight[job.url];
    if (lookup != null) {
      // A failed preview should not prevent a fresh download attempt.
      try {
        await lookup;
      } catch (_) {}
    }
    final inspection = job.playlist ? null : _recentInspection(job.url);
    final youtube = MediaLinkParser.isYouTubeHost(job.url.host);
    final arguments = <String>[
      '--newline',
      '--progress',
      '--progress-delta',
      '0.5',
      '--no-warnings',
      '--ignore-config',
      '--no-colors',
      '--continue',
      ...jsRuntimeArguments,
      if (paceYouTubeRequests && youtube) ...['--sleep-requests', '1'],
      '--no-simulate',
      '--progress-template',
      'download:${YtDlpOutputParser.progressPrefix}%(progress)j',
      '--print',
      'after_move:${YtDlpOutputParser.filePrefix}%(filepath)s',
      if (ffmpegPath != null) ...['--ffmpeg-location', ffmpegPath!],
      if (!job.playlist) '--no-playlist',
      '-f',
      ytDlpVideoSelector(job.formatSelector),
      '-o',
      job.outputTemplate,
      ...job.extraArguments,
      if (inspection != null) ...[
        '--load-info-json',
        '-',
      ] else
        job.url.toString(),
    ];

    try {
      final process = await _startProcess(arguments);
      final session = _YtDlpSession(
        process,
        youtube: youtube,
        stopProcess: _stopProcess,
      );
      if (inspection != null) {
        // Reuse the format URLs once. yt-dlp can re-extract the public link
        // itself if these URLs no longer work.
        _inspections.remove(job.url);
        process.stdin.add(utf8.encode(inspection.json));
        unawaited(process.stdin.close().catchError((Object _) {}));
      }
      return session;
    } on ProcessException catch (error) {
      throw EngineException(
        'The download engine could not start. Re-run tool/fetch_engine.ps1.',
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

/// Parses yt-dlp's stdout/stderr lines into progress updates. Kept separate
/// from the process so it can be unit-tested with captured engine output.
class YtDlpOutputParser {
  static const String progressPrefix = 'MBPROG:';
  static const String filePrefix = 'MBFILE:';

  static const List<String> _processingMarkers = [
    '[Merger]',
    '[ExtractAudio]',
    '[VideoConvertor]',
    '[VideoRemuxer]',
    '[EmbedThumbnail]',
    '[Metadata]',
    '[FixupM3u8]',
    '[SubtitlesConvertor]',
    '[MoveFiles]',
  ];

  String? filePath;
  final List<String> _errors = [];
  bool rateLimited = false;
  String? warning;

  String? get errorText => _errors.isEmpty ? null : _errors.last;

  DownloadProgress? parse(String rawLine) {
    final line = rawLine.trim();
    if (line.isEmpty) return null;

    if (line.startsWith(progressPrefix)) {
      return _parseProgress(line.substring(progressPrefix.length));
    }
    if (line.startsWith(filePrefix)) {
      filePath = line.substring(filePrefix.length).trim();
      return DownloadProgress(
        stage: DownloadStage.completed,
        fraction: 1,
        filePath: filePath,
      );
    }
    if (line.startsWith('ERROR:')) {
      _errors.add(line);
      if (YouTubeRateLimitException.matches(line)) rateLimited = true;
      return null;
    }
    if (line.contains('There are no subtitles for the requested languages')) {
      warning = 'No source subtitles matched the requested languages.';
    }
    if (line.startsWith('[download] Destination:')) {
      filePath = line.substring('[download] Destination:'.length).trim();
      return null;
    }
    if (_processingMarkers.any(line.startsWith)) {
      return const DownloadProgress(
        stage: DownloadStage.processing,
        fraction: 1,
      );
    }
    return null;
  }

  DownloadProgress? _parseProgress(String payload) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return null;

      if (decoded['status'] == 'finished') {
        return const DownloadProgress(
          stage: DownloadStage.processing,
          fraction: 1,
        );
      }

      final total =
          _num(decoded['total_bytes']) ?? _num(decoded['total_bytes_estimate']);
      final downloaded = _num(decoded['downloaded_bytes']);
      // yt-dlp reports `_percent` on a 0-100 scale, not a 0-1 fraction.
      final percent = _num(decoded['_percent']);
      var fraction = percent == null ? null : percent / 100;
      if (fraction == null &&
          total != null &&
          total > 0 &&
          downloaded != null) {
        fraction = downloaded / total;
      }

      final filename = decoded['filename'];
      if (filename is String && filename.isNotEmpty) filePath = filename;

      final etaSeconds = _num(decoded['eta']);
      return DownloadProgress(
        stage: DownloadStage.downloading,
        fraction: fraction?.clamp(0.0, 1.0),
        downloadedBytes: downloaded?.toInt(),
        totalBytes: total?.toInt(),
        speed: _num(decoded['speed'])?.toDouble(),
        eta: etaSeconds == null ? null : Duration(seconds: etaSeconds.toInt()),
        filePath: filePath,
      );
    } on FormatException {
      return null;
    }
  }
}

String? _websiteError(String stderr) {
  final text = stderr.toLowerCase();
  if (text.contains('drm protected') || text.contains('drm-protected')) {
    return 'This video is DRM-protected and cannot be downloaded.';
  }
  if (text.contains('no video found') ||
      text.contains('no video could be found') ||
      text.contains('unsupported url') ||
      text.contains('no video formats')) {
    return 'No public video found. Try a link to the specific post or video.';
  }
  if (text.contains('login required') ||
      text.contains('log in') ||
      text.contains('sign in') ||
      text.contains('requires authentication') ||
      text.contains('logged-in') ||
      text.contains('private video')) {
    return 'This video requires sign-in or is private. Try a public video.';
  }
  if (text.contains('http error 403') ||
      text.contains('not available in your country')) {
    return 'The site blocked access to this video.';
  }
  return null;
}

class _YtDlpSession implements DownloadSession {
  _YtDlpSession(this._process, {required bool youtube, this._stopProcess}) {
    final parser = YtDlpOutputParser();
    void handleLine(String line) {
      final update = parser.parse(line);
      if (update != null) _controller.add(update);
    }

    _stdoutDone = _process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach(handleLine);
    _stderrDone = _process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach(handleLine);
    _done = _finish(parser, youtube: youtube);
  }

  final Process _process;
  final Future<void> Function(Process)? _stopProcess;
  final StreamController<DownloadProgress> _controller =
      StreamController<DownloadProgress>();
  late final Future<void> _stdoutDone;
  late final Future<void> _stderrDone;
  late final Future<DownloadResult> _done;
  bool _stopped = false;

  @override
  Stream<DownloadProgress> get progress => _controller.stream;

  @override
  Future<DownloadResult> get done => _done;

  Future<DownloadResult> _finish(
    YtDlpOutputParser parser, {
    required bool youtube,
  }) async {
    final exitCode = await _process.exitCode;
    await Future.wait([_stdoutDone, _stderrDone]);
    await _controller.close();
    return DownloadResult(
      exitCode: exitCode,
      filePath: parser.filePath,
      error:
          (!youtube ? _websiteError(parser.errorText ?? '') : null) ??
          parser.errorText,
      stopped: _stopped,
      rateLimited: youtube && parser.rateLimited,
      warning: parser.warning,
    );
  }

  @override
  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    final stopProcess = _stopProcess;
    if (stopProcess == null) {
      _process.kill();
    } else {
      await stopProcess(_process);
    }
  }
}

double? _num(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}
