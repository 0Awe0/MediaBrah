import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/audio_handler.dart';
import '../../core/audio/audio_provider.dart';
import '../../core/lyrics/lrc_parser.dart';
import '../../core/services/mini_player_window.dart';
import 'eq_band_slider.dart';
import '../../core/models/media_item.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_typography.dart';

class MusicPlayerScreen extends ConsumerStatefulWidget {
  const MusicPlayerScreen({super.key, required this.item});

  final MediaItem item;

  @override
  ConsumerState<MusicPlayerScreen> createState() => _MusicPlayerScreenState();
}

class _MusicPlayerScreenState extends ConsumerState<MusicPlayerScreen> {
  late final MediaBrahAudioHandler? _handler;
  late final AndroidEqualizer? _eq;
  late final AudioPlayer _player;
  bool _ownsPlayer = false;
  bool _ready = false;
  bool _error = false;
  bool _shuffle = false;
  LoopMode _repeat = LoopMode.off;
  Timer? _sleepTimer;
  int? _sleepMinutes;
  bool _miniPlayer = false;
  dynamic _equalizer; // AndroidEqualizer when supported

  @override
  void initState() {
    super.initState();
    _handler = ref.read(audioHandlerProvider);
    if (_handler != null) {
      _player = _handler.player;
      _eq = _handler.equalizer;
    } else {
      _eq = Platform.isAndroid ? AndroidEqualizer() : null;
      _player = AudioPlayer(
        audioPipeline: AudioPipeline(
          androidAudioEffects: _eq == null ? const [] : [_eq],
        ),
      );
      _ownsPlayer = true;
    }
    _init();
  }

  Future<void> _init() async {
    try {
      final file = File(widget.item.localPath);
      if (file.existsSync()) {
        if (_handler != null) {
          if (_handler.mediaItem.value?.id != file.path) {
            await _handler.loadFile(
              file.path,
              title: widget.item.title,
              artist: widget.item.channel,
              duration: widget.item.durationSeconds == null
                  ? null
                  : Duration(seconds: widget.item.durationSeconds!),
            );
          }
        } else {
          await _player.setFilePath(file.path);
        }
      } else if (widget.item.sourceUrl != null) {
        if (_handler != null) {
          final uri = Uri.parse(widget.item.sourceUrl!);
          if (_handler.mediaItem.value?.id != uri.toString()) {
            await _handler.loadUri(
              uri,
              title: widget.item.title,
              artist: widget.item.channel,
            );
          }
        } else {
          await _player.setUrl(widget.item.sourceUrl!);
        }
      } else {
        throw StateError('No source');
      }
      if (_eq != null) {
        try {
          await _eq.setEnabled(true);
          _equalizer = _eq;
        } catch (_) {}
      }
      await _player.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    if (_miniPlayer) {
      MiniPlayerWindow.exit();
    }
    if (_ownsPlayer) {
      _player.dispose();
    }
    super.dispose();
  }

  Future<void> _toggleMiniPlayer() async {
    if (!Platform.isWindows) return;
    if (_miniPlayer) {
      await MiniPlayerWindow.exit();
    } else {
      await MiniPlayerWindow.enter();
    }
    if (mounted) setState(() => _miniPlayer = !_miniPlayer);
  }

  void _showLyrics() {
    final path = LrcParser.companionPath(widget.item.localPath);
    List<LrcLine> lines = const <LrcLine>[];
    if (path != null) {
      final file = File(path);
      if (file.existsSync()) {
        lines = LrcParser.parse(file.readAsStringSync());
      }
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final c = context.cassette;
        if (lines.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No lyrics found. Drop a .lrc file next to the audio.',
              style: TextStyle(color: c.inkMuted),
            ),
          );
        }
        return StreamBuilder<Duration>(
          stream: _player.positionStream,
          builder: (context, snap) {
            final pos = snap.data ?? Duration.zero;
            var currentIndex = 0;
            for (var i = 0; i < lines.length; i++) {
              if (lines[i].time <= pos) currentIndex = i;
            }
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.6,
              builder: (context, controller) => ListView.builder(
                controller: controller,
                itemCount: lines.length,
                itemBuilder: (context, i) => ListTile(
                  title: Text(
                    lines[i].text,
                    style: TextStyle(
                      fontWeight: i == currentIndex
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: i == currentIndex ? c.accent : c.ink,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showSleepTimer() {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in [15, 30, 45, 60])
              ListTile(
                title: Text('$m minutes'),
                onTap: () {
                  Navigator.of(context).pop();
                  _startSleepTimer(m);
                },
              ),
            ListTile(
              title: const Text('Turn off'),
              onTap: () {
                Navigator.of(context).pop();
                _cancelSleepTimer();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _startSleepTimer(int minutes) {
    _sleepTimer?.cancel();
    _sleepMinutes = minutes;
    _sleepTimer = Timer(Duration(minutes: minutes), () {
      _player.pause();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sleep timer: paused. Goodnight!')),
        );
      }
      setState(() => _sleepMinutes = null);
    });
    setState(() {});
  }

  void _cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    setState(() => _sleepMinutes = null);
  }

  Future<void> _showEq() async {
    final eq = _equalizer;
    if (eq == null) return;
    final params = await (eq as dynamic).parameters;
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (context, controller) {
            return ListView(
              controller: controller,
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  '10-band EQ',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                for (final band in params.bands)
                  EqBandSlider(
                    band: band,
                    min: params.minDecibels,
                    max: params.maxDecibels,
                  ),
              ],
            );
          },
        );
      },
    );
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: const Text('Now playing'),
        backgroundColor: Colors.transparent,
        actions: [
          if (Platform.isWindows)
            IconButton(
              tooltip: _miniPlayer ? 'Exit mini player' : 'Mini player',
              icon: Icon(
                _miniPlayer
                    ? Icons.fullscreen_rounded
                    : Icons.picture_in_picture_alt_rounded,
              ),
              onPressed: _toggleMiniPlayer,
            ),
          IconButton(
            tooltip: 'Lyrics',
            icon: const Icon(Icons.lyrics_outlined),
            onPressed: _showLyrics,
          ),
          if (_equalizer != null)
            IconButton(
              tooltip: 'Equalizer',
              icon: const Icon(Icons.equalizer_rounded),
              onPressed: _showEq,
            ),
        ],
      ),
      body: _error
          ? Center(
              child: Text(
                'Could not play this tape',
                style: TextStyle(color: c.ink),
              ),
            )
          : !_ready
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 240,
                    height: 240,
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.outline, width: 2),
                    ),
                    child: Icon(
                      Icons.audiotrack_rounded,
                      size: 96,
                      color: c.accent,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    widget.item.title,
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (widget.item.channel != null)
                    Text(
                      widget.item.channel!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const SizedBox(height: 24),
                  StreamBuilder<Duration>(
                    stream: _player.positionStream,
                    builder: (context, snap) {
                      final pos = snap.data ?? Duration.zero;
                      final dur = _player.duration ?? Duration.zero;
                      return Column(
                        children: [
                          Slider(
                            value: dur.inMilliseconds == 0
                                ? 0
                                : pos.inMilliseconds
                                      .clamp(0, dur.inMilliseconds)
                                      .toDouble(),
                            max: dur.inMilliseconds == 0
                                ? 1
                                : dur.inMilliseconds.toDouble(),
                            onChanged: (v) =>
                                _player.seek(Duration(milliseconds: v.toInt())),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _fmt(pos),
                                style: CassetteTypography.monoStyle(
                                  size: 11,
                                  color: c.inkMuted,
                                ),
                              ),
                              Text(
                                _fmt(dur),
                                style: CassetteTypography.monoStyle(
                                  size: 11,
                                  color: c.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Sleep timer',
                        icon: Icon(
                          Icons.bedtime_outlined,
                          color: _sleepMinutes == null ? c.inkMuted : c.accent,
                        ),
                        onPressed: _showSleepTimer,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.shuffle_rounded,
                          color: _shuffle ? c.accent : c.inkMuted,
                        ),
                        onPressed: () => setState(() => _shuffle = !_shuffle),
                      ),
                      IconButton(
                        iconSize: 40,
                        icon: const Icon(Icons.skip_previous_rounded),
                        onPressed: () {},
                      ),
                      StreamBuilder<PlayerState>(
                        stream: _player.playerStateStream,
                        builder: (context, snap) {
                          final playing = snap.data?.playing ?? false;
                          return IconButton(
                            iconSize: 64,
                            icon: Icon(
                              playing
                                  ? Icons.pause_circle_filled_rounded
                                  : Icons.play_circle_filled_rounded,
                              color: c.accent,
                            ),
                            onPressed: () {
                              if (playing) {
                                _player.pause();
                              } else {
                                _player.play();
                              }
                            },
                          );
                        },
                      ),
                      IconButton(
                        iconSize: 40,
                        icon: const Icon(Icons.skip_next_rounded),
                        onPressed: () {},
                      ),
                      IconButton(
                        icon: Icon(
                          _repeat == LoopMode.off
                              ? Icons.repeat_rounded
                              : _repeat == LoopMode.one
                              ? Icons.repeat_one_rounded
                              : Icons.repeat_rounded,
                          color: _repeat == LoopMode.off
                              ? c.inkMuted
                              : c.accent,
                        ),
                        onPressed: () {
                          setState(() {
                            _repeat = _repeat == LoopMode.off
                                ? LoopMode.all
                                : _repeat == LoopMode.all
                                ? LoopMode.one
                                : LoopMode.off;
                          });
                          _player.setLoopMode(_repeat);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}
