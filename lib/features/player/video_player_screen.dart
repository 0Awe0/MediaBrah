import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/models/media_item.dart';
import '../../core/settings/player_preferences.dart';
import '../../core/services/native_video.dart';
import '../../core/subtitles/subtitle_parser.dart';
import '../../core/subtitles/subtitle_sidecars.dart';
import '../../core/theme/cassette_colors.dart';
import '../../core/theme/cassette_theme.dart';
import '../library/library_provider.dart';
import 'music_player_screen.dart';
import 'player_keyboard_surface.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

class VideoPlayerScreen extends ConsumerStatefulWidget {
  const VideoPlayerScreen({super.key, required this.item});

  final MediaItem item;

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _error = false;
  double _speed = 1.0;
  bool _showControls = true;
  BoxFit? _videoFit;
  bool _fullscreen = false;
  double _volume = 1;
  double _brightness = 1;
  bool _dragBrightness = false;
  double _dragStartVolume = 1;
  double _dragStartBrightness = 1;
  bool _doubleTapLeft = false;
  String? _gestureLabel;
  double _gestureValue = 0;
  Timer? _gestureTimer;
  List<SubtitleCue> _cues = const <SubtitleCue>[];
  bool _captionsOn = false;
  bool _leaving = false;
  final _caption = ValueNotifier<String?>(null);
  final _seekPreview = ValueNotifier<Duration?>(null);
  Size _videoSize = Size.zero;
  late final PlayerPreferences _preferences;

  @override
  void initState() {
    super.initState();
    _preferences = PlayerPreferences();
    _speed = _preferences.speed;
    _volume = _preferences.volume;
    if (_preferences.savedFit case final fit?) {
      _videoFit = BoxFit.values.byName(fit);
    }
    _init();
  }

  Future<void> _init() async {
    try {
      final file = File(widget.item.localPath);
      final isLocal = file.existsSync();
      VideoPlayerController controller;
      if (isLocal) {
        controller = VideoPlayerController.file(file);
      } else if (widget.item.sourceUrl != null) {
        controller = VideoPlayerController.networkUrl(
          Uri.parse(widget.item.sourceUrl!),
        );
      } else {
        throw StateError('No media source');
      }
      _controller = controller;
      if (isLocal) unawaited(_loadCaptions(file.path));
      await controller.initialize();
      if (!mounted) return;
      await controller.setPlaybackSpeed(_speed);
      if (!mounted) return;
      await controller.setVolume(_volume);
      if (!mounted) return;
      final saved = widget.item.positionSeconds;
      if (saved > 0) {
        final total = controller.value.duration;
        final target = Duration(seconds: saved);
        final atEnd =
            total > Duration.zero &&
            target >= total - const Duration(seconds: 2);
        if (!atEnd) {
          try {
            await controller.seekTo(target);
          } catch (_) {
            // Resuming is a nicety; a failed seek must not block playback.
          }
        }
      }
      if (!mounted) return;
      controller.addListener(_onTick);
      setState(() {
        _videoSize = controller.value.size;
        _ready = true;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  void _onTick() {
    final value = _controller!.value;
    if (value.hasError && !_error) {
      setState(() => _error = true);
    } else if (value.size != _videoSize) {
      setState(() => _videoSize = value.size);
    }
    if (_captionsOn) _updateCaption(value.position);
  }

  Future<void> _loadCaptions(String path) async {
    final cues = await SubtitleSidecars.read(path);
    if (!mounted || cues.isEmpty) return;
    setState(() {
      _cues = cues;
      _captionsOn = true;
    });
    _updateCaption(_controller!.value.position);
  }

  void _toggleCaptions() {
    setState(() => _captionsOn = !_captionsOn);
    if (_captionsOn) _updateCaption(_controller!.value.position);
  }

  void _updateCaption(Duration position) {
    for (final cue in _cues) {
      if (cue.start > position) break;
      if (cue.contains(position)) {
        _caption.value = cue.text;
        return;
      }
    }
    _caption.value = null;
  }

  @override
  void dispose() {
    _gestureTimer?.cancel();
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    _caption.dispose();
    _seekPreview.dispose();
    if (_fullscreen) {
      unawaited(_setWindowFullscreen(false));
    }
    if (Platform.isAndroid) {
      NativeVideo.setBrightness(-1);
    }
    super.dispose();
  }

  Future<void> _saveProgress() async {
    final c = _controller;
    if (c == null || !_ready) return;
    final pos = c.value.position.inSeconds;
    try {
      await ref
          .read(libraryProvider.notifier)
          .updateProgress(widget.item.id, pos < 0 ? 0 : pos);
    } catch (_) {
      // Leaving the player must still work if the index cannot be saved.
    }
  }

  /// Saves the video position before any exit, including system back and
  /// handing off to the audio player.
  Future<void> _leave({bool playAsAudio = false}) async {
    if (_leaving) return;
    _leaving = true;
    await _saveProgress();
    if (!mounted) return;
    if (playAsAudio) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => MusicPlayerScreen(item: widget.item)),
      );
    } else {
      Navigator.of(context).pop();
    }
  }

  void _togglePlay() {
    final c = _controller;
    if (c == null) return;
    if (c.value.isPlaying) {
      c.pause();
    } else {
      c.play();
    }
  }

  void _seekBy(int seconds) {
    final c = _controller;
    if (c == null) return;
    final target = c.value.position + Duration(seconds: seconds);
    c.seekTo(target);
  }

  void _setSpeed(double speed) {
    _preferences.saveVideo(speed: speed);
    _controller?.setPlaybackSpeed(speed);
    setState(() => _speed = speed);
  }

  void _onVerticalStart(DragStartDetails details) {
    final width = MediaQuery.sizeOf(context).width;
    _dragBrightness = details.localPosition.dx < width / 2;
    _dragStartVolume = _volume;
    _dragStartBrightness = _brightness;
  }

  void _onVerticalUpdate(DragUpdateDetails details) {
    final height = MediaQuery.sizeOf(context).height;
    final delta = -(details.primaryDelta ?? 0) / (height * 0.6);
    if (_dragBrightness) {
      final next = (_dragStartBrightness + delta).clamp(0.1, 1.0).toDouble();
      setState(() {
        _brightness = next;
        _gestureLabel = 'Brightness';
        _gestureValue = next;
      });
      NativeVideo.setBrightness(next);
      _dragStartBrightness = next;
    } else {
      final next = (_dragStartVolume + delta).clamp(0.0, 1.0).toDouble();
      setState(() {
        _volume = next;
        _gestureLabel = 'Volume';
        _gestureValue = next;
      });
      _controller?.setVolume(next);
      _dragStartVolume = next;
    }
    _scheduleGestureHide();
  }

  void _scheduleGestureHide() {
    _gestureTimer?.cancel();
    _gestureTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _gestureLabel = null);
    });
  }

  Future<void> _toggleFullscreen() async {
    final next = !_fullscreen;
    setState(() {
      _fullscreen = next;
      // Start with a clean picture; tapping reveals the controls again.
      _showControls = !next;
    });
    await _setWindowFullscreen(next);
  }

  Future<void> _setWindowFullscreen(bool enabled) async {
    if (Platform.isAndroid) {
      await NativeVideo.setFullscreen(
        enabled,
        landscape: _videoSize.width >= _videoSize.height,
      );
      return;
    }
    if (Platform.isWindows) {
      // Hide the Windows title/menu bar as well as the app chrome.
      try {
        await windowManager.setFullScreen(enabled);
      } catch (_) {}
    }
    await SystemChrome.setEnabledSystemUIMode(
      enabled ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  void _playAsAudio() {
    unawaited(_leave(playAsAudio: true));
  }

  void _enterPip() {
    NativeVideo.enterPip();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    // Fill wide phone screens once rotation has finished. An explicit Fit,
    // Fill or Stretch choice always wins, including on the next playback.
    final fillLandscape =
        Platform.isAndroid &&
        _fullscreen &&
        _videoSize.width > _videoSize.height &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_fullscreen) {
          unawaited(_toggleFullscreen());
        } else {
          unawaited(_leave());
        }
      },
      child: PlayerKeyboardSurface(
        onRevealControls: () {
          if (!_showControls) setState(() => _showControls = true);
        },
        onKey: (key) {
          if (key == LogicalKeyboardKey.space) {
            _togglePlay();
          } else if (key == LogicalKeyboardKey.arrowRight) {
            _seekBy(10);
          } else if (key == LogicalKeyboardKey.arrowLeft) {
            _seekBy(-10);
          } else if (key == LogicalKeyboardKey.keyF) {
            _toggleFullscreen();
          } else if (key == LogicalKeyboardKey.escape && _fullscreen) {
            _toggleFullscreen();
          } else if (key == LogicalKeyboardKey.keyC && _cues.isNotEmpty) {
            _toggleCaptions();
          } else {
            return false;
          }
          return true;
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            top: !_fullscreen,
            bottom: !_fullscreen,
            left: !_fullscreen,
            right: !_fullscreen,
            child: _error
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: c.accent,
                          size: 48,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Could not play this tape',
                          style: TextStyle(color: c.creamWhite),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => unawaited(_leave()),
                          child: const Text('Go back'),
                        ),
                      ],
                    ),
                  )
                : !_ready || _controller == null
                ? const Center(child: CircularProgressIndicator())
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _showControls = !_showControls),
                    onDoubleTapDown: (details) {
                      _doubleTapLeft =
                          details.localPosition.dx <
                          MediaQuery.sizeOf(context).width / 2;
                    },
                    onDoubleTap: () => _seekBy(_doubleTapLeft ? -10 : 10),
                    onVerticalDragStart: _onVerticalStart,
                    onVerticalDragUpdate: _onVerticalUpdate,
                    onVerticalDragEnd: (_) {
                      if (!_dragBrightness) {
                        _preferences.saveVideo(volume: _volume);
                      }
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (!_videoSize.isEmpty)
                          RepaintBoundary(
                            child: FittedBox(
                              fit:
                                  _videoFit ??
                                  (fillLandscape
                                      ? BoxFit.cover
                                      : BoxFit.contain),
                              clipBehavior: Clip.hardEdge,
                              child: SizedBox(
                                width: _videoSize.width,
                                height: _videoSize.height,
                                child: VideoPlayer(_controller!),
                              ),
                            ),
                          ),
                        if (_showControls) _buildControls(context, c),
                        if (_captionsOn)
                          ValueListenableBuilder(
                            valueListenable: _caption,
                            builder: (_, text, _) => text == null
                                ? const SizedBox.shrink()
                                : _buildCaption(text),
                          ),
                        if (_gestureLabel != null)
                          _buildGestureOverlay(_gestureLabel!),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildCaption(String text) {
    return Positioned(
      left: 24,
      right: 24,
      bottom: _showControls ? 150 : 40,
      child: IgnorePointer(
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                height: 1.3,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGestureOverlay(String label) {
    final icon = label == 'Volume'
        ? (_gestureValue == 0
              ? Icons.volume_off_rounded
              : Icons.volume_up_rounded)
        : Icons.brightness_6_rounded;
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 30),
            const SizedBox(height: 6),
            Text(
              '$label ${(_gestureValue * 100).round()}%',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControls(BuildContext context, CassetteColors c) {
    final ctrl = _controller!;
    return Container(
      color: Colors.black45,
      child: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            // Top bar
            Padding(
              padding: const EdgeInsets.all(12),
              child: LayoutBuilder(
                builder: (_, constraints) {
                  final back = IconButton(
                    tooltip: 'Back',
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                    ),
                    onPressed: () => unawaited(_leave()),
                  );
                  final title = Text(
                    widget.item.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  );
                  final actions = [
                    if (_cues.isNotEmpty)
                      IconButton(
                        tooltip: _captionsOn
                            ? 'Hide subtitles'
                            : 'Show subtitles',
                        icon: Icon(
                          _captionsOn
                              ? Icons.closed_caption_rounded
                              : Icons.closed_caption_off_rounded,
                          color: Colors.white,
                        ),
                        onPressed: _toggleCaptions,
                      ),
                    // Speed
                    PopupMenuButton<double>(
                      tooltip: 'Playback speed',
                      icon: const Icon(
                        Icons.speed_rounded,
                        color: Colors.white,
                      ),
                      onSelected: _setSpeed,
                      itemBuilder: (_) => [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                          .map(
                            (s) =>
                                PopupMenuItem(value: s, child: Text('${s}x')),
                          )
                          .toList(),
                    ),
                    PopupMenuButton<BoxFit>(
                      tooltip: 'Aspect ratio',
                      icon: const Icon(
                        Icons.aspect_ratio_rounded,
                        color: Colors.white,
                      ),
                      onSelected: (v) {
                        _preferences.saveVideo(fit: v.name);
                        setState(() => _videoFit = v);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: BoxFit.contain,
                          child: Text('Fit'),
                        ),
                        PopupMenuItem(value: BoxFit.cover, child: Text('Fill')),
                        PopupMenuItem(
                          value: BoxFit.fill,
                          child: Text('Stretch'),
                        ),
                      ],
                    ),
                    IconButton(
                      tooltip: 'Play as audio',
                      icon: const Icon(
                        Icons.headphones_rounded,
                        color: Colors.white,
                      ),
                      onPressed: _playAsAudio,
                    ),
                    if (NativeVideo.supportsPip)
                      IconButton(
                        tooltip: 'Picture in picture',
                        icon: const Icon(
                          Icons.picture_in_picture_alt_rounded,
                          color: Colors.white,
                        ),
                        onPressed: _enterPip,
                      ),
                  ];
                  final fullscreen = IconButton(
                    tooltip: _fullscreen ? 'Exit fullscreen' : 'Fullscreen',
                    icon: Icon(
                      _fullscreen
                          ? Icons.fullscreen_exit_rounded
                          : Icons.fullscreen_rounded,
                      color: Colors.white,
                    ),
                    onPressed: _toggleFullscreen,
                  );
                  if (constraints.maxWidth < 400) {
                    return Column(
                      children: [
                        Row(
                          children: [
                            back,
                            Expanded(child: title),
                            fullscreen,
                          ],
                        ),
                        Wrap(
                          alignment: WrapAlignment.center,
                          children: actions,
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      back,
                      Expanded(child: title),
                      ...actions,
                      fullscreen,
                    ],
                  );
                },
              ),
            ),
            const Spacer(),
            ValueListenableBuilder(
              valueListenable: ctrl,
              builder: (_, value, _) => ValueListenableBuilder(
                valueListenable: _seekPreview,
                builder: (_, preview, _) =>
                    _buildTransport(c, ctrl, value, preview),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransport(
    CassetteColors c,
    VideoPlayerController ctrl,
    VideoPlayerValue value,
    Duration? preview,
  ) {
    final pos = preview ?? value.position;
    final dur = value.duration;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Seek bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Slider(
            value: pos.inMilliseconds.toDouble().clamp(
              0,
              dur.inMilliseconds > 0 ? dur.inMilliseconds.toDouble() : 1,
            ),
            max: dur.inMilliseconds > 0 ? dur.inMilliseconds.toDouble() : 1,
            activeColor: c.accent,
            inactiveColor: Colors.white24,
            label: _fmt(pos),
            semanticFormatterCallback: (value) =>
                'Playback position ${_fmt(Duration(milliseconds: value.round()))} '
                'of ${_fmt(dur)}',
            onChanged: dur > Duration.zero
                ? (value) =>
                      _seekPreview.value = Duration(milliseconds: value.round())
                : null,
            onChangeEnd: (value) async {
              final target = Duration(milliseconds: value.round());
              try {
                await ctrl.seekTo(target);
              } finally {
                if (mounted && _seekPreview.value == target) {
                  _seekPreview.value = null;
                }
              }
            },
          ),
        ),
        // Time
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_fmt(pos), style: const TextStyle(color: Colors.white70)),
              Text(_fmt(dur), style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),
        // Controls
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Rewind 10 seconds',
              icon: const Icon(Icons.replay_10_rounded, color: Colors.white),
              onPressed: () => _seekBy(-10),
            ),
            IconButton(
              tooltip: value.isPlaying ? 'Pause' : 'Play',
              iconSize: 56,
              icon: Icon(
                value.isPlaying
                    ? Icons.pause_circle_filled_rounded
                    : Icons.play_circle_filled_rounded,
                color: Colors.white,
              ),
              onPressed: _togglePlay,
            ),
            IconButton(
              tooltip: 'Forward 10 seconds',
              icon: const Icon(Icons.forward_10_rounded, color: Colors.white),
              onPressed: () => _seekBy(10),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final h = d.inHours;
    if (h > 0) return '$h:$m:$s';
    return '$m:$s';
  }
}
