import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/models/media_item.dart';
import '../../core/theme/cassette_colors.dart';
import '../../core/theme/cassette_theme.dart';
import '../library/library_provider.dart';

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
  BoxFit _videoFit = BoxFit.contain;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final file = File(widget.item.localPath);
      VideoPlayerController controller;
      if (file.existsSync()) {
        controller = VideoPlayerController.file(file);
      } else if (widget.item.sourceUrl != null) {
        controller = VideoPlayerController.networkUrl(
          Uri.parse(widget.item.sourceUrl!),
        );
      } else {
        throw StateError('No media source');
      }
      await controller.initialize();
      await controller.setPlaybackSpeed(_speed);
      controller.addListener(_onTick);
      if (mounted) {
        setState(() {
          _controller = controller;
          _ready = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _saveProgress() async {
    final c = _controller;
    if (c == null) return;
    final pos = c.value.position.inSeconds;
    final repo = ref.read(libraryRepositoryProvider);
    await repo.updateProgress(widget.item.id, pos);
  }

  void _togglePlay() {
    final c = _controller;
    if (c == null) return;
    if (c.value.isPlaying) {
      c.pause();
    } else {
      c.play();
    }
    setState(() {});
  }

  void _seekBy(int seconds) {
    final c = _controller;
    if (c == null) return;
    final target = c.value.position + Duration(seconds: seconds);
    c.seekTo(target);
  }

  void _setSpeed(double speed) {
    _controller?.setPlaybackSpeed(speed);
    setState(() => _speed = speed);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    return KeyboardListener(
      focusNode: FocusNode()..requestFocus(),
      onKeyEvent: (event) {
        if (event is! KeyDownEvent) return;
        if (event.logicalKey == LogicalKeyboardKey.space) {
          _togglePlay();
        } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
          _seekBy(10);
        } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          _seekBy(-10);
        } else if (event.logicalKey == LogicalKeyboardKey.keyF) {
          // Fullscreen toggle placeholder
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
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
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Go back'),
                      ),
                    ],
                  ),
                )
              : !_ready || _controller == null
              ? const Center(child: CircularProgressIndicator())
              : GestureDetector(
                  onTap: () => setState(() => _showControls = !_showControls),
                  onDoubleTap: () => _seekBy(10),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: FittedBox(
                          fit: _videoFit,
                          child: SizedBox(
                            width: _controller!.value.size.width,
                            height: _controller!.value.size.height,
                            child: VideoPlayer(_controller!),
                          ),
                        ),
                      ),
                      if (_showControls) _buildControls(context, c),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildControls(BuildContext context, CassetteColors c) {
    final ctrl = _controller!;
    final pos = ctrl.value.position;
    final dur = ctrl.value.duration;
    return Container(
      color: Colors.black45,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // Top bar
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                  onPressed: () {
                    final nav = Navigator.of(context);
                    _saveProgress().then((_) {
                      if (mounted) nav.pop();
                    });
                  },
                ),
                Expanded(
                  child: Text(
                    widget.item.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // Speed
                PopupMenuButton<double>(
                  icon: const Icon(Icons.speed_rounded, color: Colors.white),
                  onSelected: _setSpeed,
                  itemBuilder: (_) => [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                      .map((s) => PopupMenuItem(value: s, child: Text('${s}x')))
                      .toList(),
                ),
                PopupMenuButton<BoxFit>(
                  icon: const Icon(
                    Icons.aspect_ratio_rounded,
                    color: Colors.white,
                  ),
                  onSelected: (v) => setState(() => _videoFit = v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: BoxFit.contain, child: Text('Fit')),
                    PopupMenuItem(value: BoxFit.cover, child: Text('Fill')),
                    PopupMenuItem(value: BoxFit.fill, child: Text('Stretch')),
                  ],
                ),
                IconButton(
                  icon: const Icon(
                    Icons.fullscreen_rounded,
                    color: Colors.white,
                  ),
                  onPressed: () {},
                ),
              ],
            ),
          ),
          const Spacer(),
          // Seek bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: VideoProgressIndicator(
              ctrl,
              allowScrubbing: true,
              colors: VideoProgressColors(
                playedColor: c.accent,
                bufferedColor: Colors.white24,
                backgroundColor: Colors.white12,
              ),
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
                icon: const Icon(Icons.replay_10_rounded, color: Colors.white),
                onPressed: () => _seekBy(-10),
              ),
              IconButton(
                iconSize: 56,
                icon: Icon(
                  ctrl.value.isPlaying
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_filled_rounded,
                  color: Colors.white,
                ),
                onPressed: _togglePlay,
              ),
              IconButton(
                icon: const Icon(Icons.forward_10_rounded, color: Colors.white),
                onPressed: () => _seekBy(10),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ),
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
