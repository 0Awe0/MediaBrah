import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/audio_handler.dart';
import '../../core/audio/audio_provider.dart';
import '../../core/lyrics/lrc_parser.dart';
import '../../core/player/deck_playback.dart';
import '../../core/player/playback_order.dart';
import '../../core/services/mini_player_window.dart';
import '../../core/models/media_item.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_typography.dart';
import '../../widgets/page_layout.dart';
import 'eq_band_slider.dart';
import '../../widgets/waveform_seek_bar.dart';
import '../../core/settings/equalizer_preferences.dart';
import '../../core/settings/player_preferences.dart';
import 'music_keyboard_controls.dart';

class MusicPlayerScreen extends ConsumerStatefulWidget {
  const MusicPlayerScreen({
    super.key,
    required this.item,
    this.queue,
    this.startAt,
  });

  final MediaItem item;

  /// Optional play queue; [item] must be one of its entries.
  final List<MediaItem>? queue;

  /// Desktop playback position to continue from when the deck hands off.
  final Duration? startAt;

  @override
  ConsumerState<MusicPlayerScreen> createState() => _MusicPlayerScreenState();
}

class _MusicPlayerScreenState extends ConsumerState<MusicPlayerScreen> {
  late final MediaBrahAudioHandler? _handler;
  late final AndroidEqualizer? _eq;
  late final AudioPlayer _player;
  DeckPlayback? _deck;
  bool _ownsPlayer = false;
  bool _startApplied = false;
  bool _ready = false;
  bool _error = false;
  String? _errorMessage;
  bool _shuffle = false;
  LoopMode _repeat = LoopMode.off;
  Timer? _sleepTimer;
  int? _sleepMinutes;
  bool _miniPlayer = false;
  AndroidEqualizer? _equalizer;
  late final List<MediaItem> _queue;
  int _index = 0;
  StreamSubscription<ProcessingState>? _stateSub;
  bool _advancing = false;
  late final PlayerPreferences _preferences;

  MediaItem get _item {
    if (_queue.isEmpty) return widget.item;
    if (_index < 0 || _index >= _queue.length) _index = 0;
    return _queue[_index];
  }

  @override
  void initState() {
    super.initState();
    _preferences = PlayerPreferences();
    _shuffle = _preferences.shuffle;
    _repeat = LoopMode.values.byName(_preferences.repeat);
    _queue = widget.queue == null || widget.queue!.isEmpty
        ? <MediaItem>[widget.item]
        : List<MediaItem>.of(widget.queue!);
    _index = _queue.indexWhere((item) => item.id == widget.item.id);
    if (_index < 0) _index = 0;

    _handler = ref.read(audioHandlerProvider);
    if (_handler == null && Platform.isWindows) {
      _deck = ref.read(deckPlaybackProvider);
    }
    if (_handler != null) {
      _player = _handler.player;
      _eq = _handler.equalizer;
    } else if (_deck != null) {
      // The desktop deck already owns one player; share it so the full player
      // and the shelf cannot play two tracks at once.
      _player = _deck!.player;
      _eq = null;
    } else {
      _eq = Platform.isAndroid ? AndroidEqualizer() : null;
      _player = AudioPlayer(
        audioPipeline: AudioPipeline(
          androidAudioEffects: _eq == null ? const [] : [_eq],
        ),
      );
      _ownsPlayer = true;
    }
    _stateSub = _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed &&
          mounted &&
          _ready &&
          !_advancing) {
        _advancing = true;
        _onCompleted().whenComplete(() => _advancing = false);
      }
    });
    _syncSkipHandlers();
    _init();
  }

  /// Route lock-screen/notification/Bluetooth next & previous buttons to the
  /// player's in-memory queue while this screen is alive.
  void _syncSkipHandlers() {
    final canSkip = _queue.length > 1;
    _handler?.setSkipHandlers(
      onNext: canSkip ? _next : null,
      onPrevious: canSkip ? _previous : null,
      enabled: canSkip,
    );
    _deck?.setSkipHandlers(
      onNext: canSkip ? _next : null,
      onPrevious: canSkip ? _previous : null,
      enabled: canSkip,
    );
  }

  Uri? _artUriFor(MediaItem item) {
    final path = item.thumbnailPath;
    if (path != null && path.isNotEmpty) {
      final thumbnail = File(path);
      if (thumbnail.existsSync()) return thumbnail.uri;
    }
    final url = item.thumbnailUrl;
    if (url != null && url.isNotEmpty) return Uri.tryParse(url);
    return null;
  }

  Future<void> _onCompleted() async {
    if (_queue.isEmpty) {
      await _player.pause();
      await _player.seek(Duration.zero);
      return;
    }
    if (_index < 0 || _index >= _queue.length) {
      _index = _queue.length - 1;
    }
    final action = PlaybackOrder.nextAction(
      current: _index.clamp(0, _queue.length - 1),
      length: _queue.length,
      shuffle: _shuffle,
      repeatAll: _repeat == LoopMode.all,
      repeatOne: _repeat == LoopMode.one,
    );
    if (action.restart) {
      await _player.seek(Duration.zero);
      unawaited(_player.play());
      return;
    }
    final next = action.next;
    if (next == null) {
      await _player.pause();
      await _player.seek(Duration.zero);
      return;
    }
    if (next >= _queue.length) {
      await _player.pause();
      await _player.seek(Duration.zero);
      return;
    }
    await _playAt(next);
  }

  Future<void> _init() async {
    try {
      // This screen owns the queue. Looping the player's single loaded source
      // would prevent completion events from advancing repeat-all to the next tape.
      await _player.setLoopMode(LoopMode.off);
      // Android 13+ hides the media notification unless notification access is
      // granted. Ask when playback starts so the prompt appears in context.
      if (Platform.isAndroid) {
        try {
          await FlutterForegroundTask.requestNotificationPermission();
        } catch (_) {}
      }
      final item = _item;
      final file = File(item.localPath);
      final url = item.sourceUrl?.trim() ?? '';
      if (_handler != null) {
        if (file.existsSync()) {
          if (_handler.mediaItem.value?.id != file.path) {
            await _handler.loadFile(
              file.path,
              title: _item.title,
              artist: _item.channel,
              duration: _item.durationSeconds == null
                  ? null
                  : Duration(seconds: _item.durationSeconds!),
              artUri: _artUriFor(_item),
            );
          }
        } else if (url.isNotEmpty) {
          final uri = Uri.parse(url);
          if (_handler.mediaItem.value?.id != uri.toString()) {
            await _handler.loadUri(
              uri,
              title: _item.title,
              artist: _item.channel,
              artUri: _artUriFor(_item),
            );
          }
        } else {
          throw StateError('No source');
        }
      } else if (_deck != null) {
        if (!_deck!.isLoaded(item)) {
          await _deck!.load(item);
        } else if (!_startApplied && widget.startAt != null) {
          final total = _player.duration;
          final target = total != null && widget.startAt! > total
              ? total
              : widget.startAt!;
          await _player.seek(target);
        }
        _startApplied = true;
      } else if (item.localPath.trim().isNotEmpty && file.existsSync()) {
        await _player.setFilePath(file.path);
      } else if (url.isNotEmpty) {
        await _player.setUrl(url);
      } else {
        throw StateError('No source');
      }
      if (_eq != null) {
        try {
          await _eq.setEnabled(true);
          final parameters = await _eq.parameters;
          final saved = EqualizerPreferences.load();
          for (final band in parameters.bands) {
            await band.setGain(
              saved.gainFor(
                band.centerFrequency,
                parameters.minDecibels,
                parameters.maxDecibels,
              ),
            );
          }
          _equalizer = _eq;
        } catch (_) {}
      }
      // `play()` only completes when playback pauses or ends, so never await
      // it before showing the player. Load errors above already reach the
      // error state; this catch covers errors raised after loading.
      if (mounted) setState(() => _ready = true);
      unawaited(
        _player.play().catchError((Object e) {
          if (mounted) {
            setState(() {
              _error = true;
              _errorMessage = e.toString();
            });
          }
        }),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = true;
          _errorMessage = e.toString();
        });
      }
    }
  }

  Future<void> _playAt(int index) async {
    if (index < 0 || index >= _queue.length || index == _index) return;
    setState(() {
      _index = index;
      _ready = false;
      _error = false;
      _errorMessage = null;
    });
    await _init();
  }

  void _toggleShuffle() {
    setState(() => _shuffle = !_shuffle);
    _preferences.saveMusic(shuffle: _shuffle);
  }

  void _togglePlay() {
    if (_player.playing) {
      _player.pause();
    } else {
      _player.play();
    }
  }

  void _seekBy(Duration offset) {
    final total = _player.duration;
    var target = _player.position + offset;
    if (target < Duration.zero) target = Duration.zero;
    if (total != null && target > total) target = total;
    _player.seek(target);
  }

  void _showKeyboardHelp() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Music keyboard controls'),
        content: const Text(
          'Space: play / pause\n'
          'Left / Right: seek 10 seconds\n'
          'N / P: next / previous tape\n\n'
          'Shortcuts work when the player surface has focus. '
          'Tab moves between controls; focused buttons and sliders keep '
          'their normal keyboard behavior.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _next() async {
    if (_queue.length < 2) return;
    await _playAt((_index + 1) % _queue.length);
  }

  Future<void> _previous() async {
    if (_queue.length < 2) return;
    await _playAt((_index - 1 + _queue.length) % _queue.length);
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _stateSub?.cancel();
    _handler?.setSkipHandlers(enabled: false);
    _deck?.setSkipHandlers(enabled: false);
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
    final path = LrcParser.companionPath(_item.localPath);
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
    final params = await eq.parameters;
    if (!mounted) return;
    final bands = params.bands;
    final minDb = params.minDecibels;
    final maxDb = params.maxDecibels;
    var version = 0;
    var applying = false;
    var selectedPreset = EqualizerPreferences.load().preset;
    String? error;

    void save(String preset) {
      EqualizerPreferences(
        preset: preset,
        gains: {
          for (final band in bands)
            band.centerFrequency.toStringAsFixed(0): band.gain,
        },
      ).save();
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Future<void> applyPreset(String preset) async {
              setSheetState(() {
                applying = true;
                error = null;
              });
              try {
                for (final band in bands) {
                  await band.setGain(
                    EqualizerPreferences.curve(
                      preset,
                      band.centerFrequency,
                    ).clamp(minDb, maxDb),
                  );
                }
                save(preset);
                selectedPreset = preset;
              } catch (_) {
                error = 'Could not apply the preset. Try again.';
              } finally {
                if (context.mounted) {
                  setSheetState(() {
                    applying = false;
                    version++;
                  });
                }
              }
            }

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.78,
              maxChildSize: 0.95,
              builder: (context, controller) => ListView(
                controller: controller,
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    '${bands.length}-band equalizer',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Preset: $selectedPreset · Release a slider to apply.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in const [
                        'Flat',
                        'Bass',
                        'Vocal',
                        'Treble',
                        'Loudness',
                      ])
                        ActionChip(
                          label: Text(preset),
                          onPressed: applying
                              ? null
                              : () => applyPreset(preset),
                        ),
                    ],
                  ),
                  const Divider(height: 24),
                  if (error != null) Text(error!),
                  for (var index = 0; index < bands.length; index++)
                    AbsorbPointer(
                      absorbing: applying,
                      child: EqBandSlider(
                        key: ValueKey('eq-$version-$index'),
                        band: bands[index],
                        min: minDb,
                        max: maxDb,
                        onApplied: () {
                          save('Custom');
                          if (context.mounted) {
                            setSheetState(() => selectedPreset = 'Custom');
                          }
                        },
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'Settings are saved for Android audio on this device.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showQueue() {
    final c = context.cassette;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.background,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          minChildSize: 0.3,
          builder: (context, scrollController) {
            return Column(
              children: [
                // Handle bar
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: c.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Up next (${_queue.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (_queue.length > 1)
                        TextButton.icon(
                          icon: const Icon(Icons.shuffle_rounded, size: 18),
                          label: const Text('Shuffle all'),
                          onPressed: () {
                            _toggleShuffle();
                            Navigator.of(context).pop();
                          },
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                // Queue list
                Expanded(
                  child: ReorderableListView.builder(
                    header: null,
                    footer: null,
                    padding: EdgeInsets.zero,
                    proxyDecorator: (child, index, animation) {
                      return Material(
                        elevation: 8,
                        color: c.surface,
                        child: child,
                      );
                    },
                    onReorderItem: _queue.length > 1
                        ? (oldIndex, newIndex) {
                            setState(() {
                              final item = _queue.removeAt(oldIndex);
                              _queue.insert(newIndex, item);
                              // Adjust current index if needed
                              if (oldIndex == _index) {
                                _index = newIndex;
                              } else if (oldIndex < _index &&
                                  newIndex >= _index) {
                                _index--;
                              } else if (oldIndex > _index &&
                                  newIndex <= _index) {
                                _index++;
                              }
                            });
                            _syncSkipHandlers();
                          }
                        : null,
                    itemCount: _queue.length,
                    itemBuilder: (context, index) {
                      final item = _queue[index];
                      final isCurrent = index == _index;
                      return _QueueTile(
                        key: ValueKey(item.id),
                        item: item,
                        isCurrent: isCurrent,
                        onTap: () {
                          if (index != _index) {
                            setState(() => _playAt(index));
                          }
                          Navigator.of(context).pop();
                        },
                        onRemove: _queue.length > 1
                            ? () {
                                setState(() {
                                  _queue.removeAt(index);
                                  if (index <= _index && _index > 0) {
                                    _index--;
                                  }
                                  if (_queue.isEmpty) {
                                    _index = 0;
                                  }
                                });
                                _syncSkipHandlers();
                              }
                            : null,
                      );
                    },
                  ),
                ),
                // Clear queue button
                if (_queue.length > 1)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: FilledButton.tonalIcon(
                      icon: const Icon(Icons.clear_all_rounded),
                      label: const Text('Clear queue'),
                      onPressed: () {
                        setState(() {
                          _queue
                            ..clear()
                            ..add(_item);
                          _index = 0;
                        });
                        _syncSkipHandlers();
                        Navigator.of(context).pop();
                      },
                    ),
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

  Widget _albumArtFallback(BuildContext context) {
    final c = context.cassette;
    return Center(
      child: Icon(Icons.audiotrack_rounded, size: 96, color: c.accent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    return MusicKeyboardControls(
      enabled: _ready && !_error && !_advancing,
      onTogglePlay: _togglePlay,
      onSeek: _seekBy,
      onNext: _queue.length > 1 ? _next : null,
      onPrevious: _queue.length > 1 ? _previous : null,
      child: Scaffold(
        backgroundColor: c.background,
        appBar: AppBar(
          title: const Text('Now playing'),
          backgroundColor: Colors.transparent,
          actions: [
            if (Platform.isWindows)
              IconButton(
                tooltip: 'Keyboard controls',
                icon: const Icon(Icons.keyboard_rounded),
                onPressed: _showKeyboardHelp,
              ),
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
            if (_queue.length > 1)
              IconButton(
                tooltip: 'Queue',
                icon: const Icon(Icons.queue_music_rounded),
                onPressed: _showQueue,
              ),
          ],
        ),
        body: _error
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        color: c.danger,
                        size: 48,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Could not play this tape',
                        style: TextStyle(color: c.ink),
                        textAlign: TextAlign.center,
                      ),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _errorMessage!,
                          style: CassetteTypography.monoStyle(
                            size: 10,
                            color: c.inkMuted,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Go back'),
                      ),
                    ],
                  ),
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
                      clipBehavior: Clip.antiAlias,
                      child: _item.thumbnailPath != null
                          ? Image.file(
                              File(_item.thumbnailPath!),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  _albumArtFallback(context),
                            )
                          : _item.thumbnailUrl != null
                          ? Image.network(
                              _item.thumbnailUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  _albumArtFallback(context),
                            )
                          : _albumArtFallback(context),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      _item.title,
                      style: Theme.of(context).textTheme.titleLarge,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (_item.channel != null)
                      Text(
                        _item.channel!,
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
                            WaveformSeekBar(
                              position: pos,
                              duration: dur,
                              onSeek: _player.seek,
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
                            color: _sleepMinutes == null
                                ? c.inkMuted
                                : c.accent,
                          ),
                          onPressed: _showSleepTimer,
                        ),
                        IconButton(
                          tooltip: _shuffle
                              ? 'Disable shuffle'
                              : 'Enable shuffle',
                          icon: Icon(
                            Icons.shuffle_rounded,
                            color: _shuffle ? c.accent : c.inkMuted,
                          ),
                          onPressed: _toggleShuffle,
                        ),
                        IconButton(
                          tooltip: 'Previous tape',
                          iconSize: 40,
                          icon: const Icon(Icons.skip_previous_rounded),
                          onPressed: _previous,
                        ),
                        StreamBuilder<PlayerState>(
                          stream: _player.playerStateStream,
                          builder: (context, snap) {
                            final playing = snap.data?.playing ?? false;
                            return IconButton(
                              tooltip: playing ? 'Pause' : 'Play',
                              iconSize: 64,
                              icon: Icon(
                                playing
                                    ? Icons.pause_circle_filled_rounded
                                    : Icons.play_circle_filled_rounded,
                                color: c.accent,
                              ),
                              onPressed: _togglePlay,
                            );
                          },
                        ),
                        IconButton(
                          tooltip: 'Next tape',
                          iconSize: 40,
                          icon: const Icon(Icons.skip_next_rounded),
                          onPressed: _next,
                        ),
                        IconButton(
                          tooltip: 'Repeat: ${_repeat.name}',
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
                            _preferences.saveMusic(repeat: _repeat.name);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Tile for a single queue item in the queue bottom sheet.
class _QueueTile extends StatelessWidget {
  const _QueueTile({
    super.key,
    required this.item,
    required this.isCurrent,
    required this.onTap,
    this.onRemove,
  });

  final MediaItem item;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    return CassettePanel(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: item.thumbnailPath != null
                  ? Image.file(
                      File(item.thumbnailPath!),
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                    )
                  : item.thumbnailUrl != null
                  ? Image.network(
                      item.thumbnailUrl!,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                    )
                  : Container(
                      width: 48,
                      height: 48,
                      color: c.surface,
                      child: Icon(
                        item.kind == MediaKind.audio
                            ? Icons.audiotrack_rounded
                            : Icons.movie_rounded,
                        color: c.accent,
                      ),
                    ),
            ),
            if (isCurrent)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: c.accent.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.equalizer_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
          ],
        ),
        title: Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: isCurrent ? FontWeight.w600 : FontWeight.normal,
            color: isCurrent ? c.accent : c.ink,
          ),
        ),
        subtitle: item.channel != null
            ? Text(
                item.channel!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.inkMuted),
              )
            : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onRemove != null)
              IconButton(
                icon: Icon(Icons.close_rounded, color: c.inkMuted, size: 20),
                onPressed: onRemove,
                tooltip: 'Remove from queue',
              ),
            Icon(Icons.drag_indicator_rounded, color: c.inkMuted, size: 24),
          ],
        ),
        onTap: onTap,
        selected: isCurrent,
        selectedTileColor: c.accent.withValues(alpha: 0.08),
      ),
    );
  }
}
