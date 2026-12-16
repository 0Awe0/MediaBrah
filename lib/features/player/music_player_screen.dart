import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart' show AudioServiceShuffleMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/audio_handler.dart';
import '../../core/audio/audio_provider.dart';
import '../../core/lyrics/lrc_parser.dart';
import '../../core/lyrics/track_lyrics.dart';
import '../../core/subtitles/subtitle_parser.dart';
import '../../core/subtitles/subtitle_sidecars.dart';
import '../../core/player/deck_playback.dart';
import '../../core/player/playback_order.dart';
import '../../core/player/sleep_timer.dart';
import '../../core/services/mini_player_window.dart';
import '../../core/models/media_item.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_typography.dart';
import '../../widgets/page_layout.dart';
import 'eq_band_slider.dart';
import '../../widgets/waveform_seek_bar.dart';
import '../../core/settings/equalizer_preferences.dart';
import '../../core/settings/player_preferences.dart';
import '../library/library_provider.dart';
import 'music_keyboard_controls.dart';

class MusicPlayerScreen extends ConsumerStatefulWidget {
  const MusicPlayerScreen({
    super.key,
    required this.item,
    this.queue,
    this.startAt,
  }) : _attachToSession = false;

  /// Opens the existing playback session, including when it is paused.
  const MusicPlayerScreen.nowPlaying({
    super.key,
    required this.item,
    this.queue,
  }) : startAt = null,
       _attachToSession = true;

  final MediaItem item;

  /// Optional play queue; [item] must be one of its entries.
  final List<MediaItem>? queue;

  /// Desktop playback position to continue from when the deck hands off.
  final Duration? startAt;
  final bool _attachToSession;

  @override
  ConsumerState<MusicPlayerScreen> createState() => _MusicPlayerScreenState();
}

class _MusicPlayerScreenState extends ConsumerState<MusicPlayerScreen> {
  late final MediaBrahAudioHandler? _handler;
  late final AndroidEqualizer? _eq;
  late final AudioPlayer _player;
  late final Stream<Duration> _timeline = _player.positionStream.distinct(
    (previous, current) =>
        previous.inMilliseconds ~/ 100 == current.inMilliseconds ~/ 100,
  );
  DeckPlayback? _deck;
  bool _ownsPlayer = false;
  bool _startApplied = false;
  bool _ready = false;
  bool _error = false;
  String? _errorMessage;
  bool _shuffle = false;
  LoopMode _repeat = LoopMode.off;
  bool _miniPlayer = false;
  bool _miniPlayerBusy = false;
  AndroidEqualizer? _equalizer;
  late List<MediaItem> _queue;
  List<String>? _shuffledOrder;
  int _index = 0;
  StreamSubscription<ProcessingState>? _stateSub;
  StreamSubscription<SequenceState>? _queueSub;
  StreamSubscription<PlayerException>? _errorSub;
  bool _advancing = false;
  late final PlayerPreferences _preferences;
  LibraryNotifier? _library;
  Timer? _progressTimer;
  double _speed = 1;
  String? _resumeItemId;
  Duration? _resumeAt;

  MediaItem get _item {
    if (_queue.isEmpty) return widget.item;
    if (_index < 0 || _index >= _queue.length) _index = 0;
    return _queue[_index];
  }

  List<String> get _desktopOrder {
    final ids = _queue.map((item) => item.id).toList(growable: false);
    if (!_shuffle) return ids;
    final remaining = ids.toSet();
    final order = _shuffledOrder?.where(remaining.contains).toList();
    if (order != null && order.length == ids.length) return order;
    return _shuffledOrder = PlaybackOrder.shuffled(ids, _item.id);
  }

  @override
  void initState() {
    super.initState();
    _preferences = PlayerPreferences();
    _shuffle = _preferences.shuffle;
    _repeat = LoopMode.values.byName(_preferences.repeat);
    _speed = _preferences.musicSpeed;
    if (ref.read(libraryProvider.exists)) {
      _library = ref.read(libraryProvider.notifier);
    }
    _resumeItemId = widget._attachToSession ? null : widget.item.id;
    _resumeAt = widget._attachToSession
        ? null
        : widget.startAt ?? _savedResume(widget.item);
    _progressTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_player.playing) unawaited(_saveCurrentProgress());
    });
    _miniPlayer = Platform.isWindows && MiniPlayerWindow.isActive;
    _queue = widget.queue == null || widget.queue!.isEmpty
        ? <MediaItem>[widget.item]
        : List<MediaItem>.of(widget.queue!);
    _index = _queue.indexWhere((item) => item.id == widget.item.id);
    if (_index < 0) _index = 0;

    _handler = ref.read(audioHandlerProvider);
    if (_handler == null && Platform.isWindows) {
      _deck = ref.read(deckPlaybackProvider);
      if (widget._attachToSession) _shuffledOrder = _deck?.shuffledOrder;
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
    if (_handler != null) {
      _queueSub = _player.sequenceStateStream.listen((state) {
        if (mounted && _ready) setState(() => _syncNativeQueue(state));
      });
      _errorSub = _player.errorStream.listen((error) {
        if (_ready) _showPlaybackError(error);
      });
    } else {
      _stateSub = _player.processingStateStream.listen((state) {
        // Windows can report playing=false alongside a natural completion.
        if (state == ProcessingState.completed &&
            _player.processingState == ProcessingState.completed &&
            mounted &&
            _ready &&
            !_advancing) {
          _advancing = true;
          unawaited(
            _onCompleted()
                .catchError(_showPlaybackError)
                .whenComplete(() => _advancing = false),
          );
        }
      });
    }
    _syncSkipHandlers();
    _init(attachToSession: widget._attachToSession);
  }

  /// The Windows deck borrows this screen's queue for its media controls.
  void _syncSkipHandlers() {
    final canSkip = _queue.length > 1;
    _deck?.setSkipHandlers(
      onNext: canSkip ? _next : null,
      onPrevious: canSkip ? _previous : null,
      enabled: canSkip,
      queue: _queue,
      shuffledOrder: _shuffle ? _desktopOrder : null,
    );
  }

  void _syncNativeQueue(SequenceState state) {
    _queue = _handler!.itemsIn(state);
    _index = state.currentIndex ?? 0;
    _shuffle = state.shuffleModeEnabled;
    _repeat = state.loopMode;
  }

  void _showPlaybackError(Object error) {
    if (!mounted) return;
    setState(() {
      _error = true;
      _errorMessage = error.toString();
    });
  }

  Duration? _savedResume(MediaItem item) {
    final saved = item.positionSeconds;
    if (saved <= 0) return null;
    return _boundedResume(Duration(seconds: saved), item);
  }

  Duration? _boundedResume(Duration? target, MediaItem item) {
    if (target == null || target <= Duration.zero) return null;
    final seconds = item.durationSeconds;
    if (seconds != null && seconds > 0) {
      final total = Duration(seconds: seconds);
      if (target >= total - const Duration(seconds: 2)) return null;
      if (target > total) return total;
    }
    return target;
  }

  Duration? _consumeResume(MediaItem item) {
    final target = item.id == _resumeItemId ? _resumeAt : null;
    _resumeItemId = null;
    _resumeAt = null;
    return _boundedResume(target, item);
  }

  Future<void> _seekResume(Duration target) async {
    if (target <= Duration.zero) return;
    var sought = target;
    final total = _player.duration;
    if (total != null && total > Duration.zero) {
      if (target >= total - const Duration(seconds: 2)) return;
      if (target > total) sought = total;
    }
    try {
      await _player.seek(sought);
    } catch (_) {
      // Resuming is a convenience; a failed seek must not block playback.
    }
  }

  Future<void> _saveCurrentProgress({int? seconds}) async {
    final library = _library;
    if (library == null) return;
    if (seconds == null && (!_ready || _error)) return;
    final item = _item;
    final value = seconds ?? _player.position.inSeconds;
    final position = value < 0 ? 0 : value;
    try {
      await library.updateProgress(item.id, position);
    } catch (_) {
      // Playback must keep working if saved progress cannot be written.
    }
  }

  Future<void> _onCompleted() async {
    await _saveCurrentProgress(seconds: 0);
    // Repeat-all used to replay the exact same shuffled rotation every cycle.
    // Draw a brand new pass whenever the current one wraps instead.
    if (_shuffle &&
        _repeat == LoopMode.all &&
        _queue.length > 1 &&
        _item.id == _desktopOrder.last) {
      await _startFreshPass(saveCurrent: false);
      return;
    }
    final action = PlaybackOrder.nextAction(
      order: _desktopOrder,
      current: _item.id,
      repeat: _repeat,
    );
    if (action.restart) {
      await _player.pause();
      await _player.seek(Duration.zero);
      if (mounted) unawaited(_player.play().catchError(_showPlaybackError));
      return;
    }
    final next = action.next;
    if (next == null) {
      await _player.pause();
      await _player.seek(Duration.zero);
      return;
    }
    if (mounted) {
      await _playAt(
        _queue.indexWhere((item) => item.id == next),
        automatic: true,
        saveCurrent: false,
      );
    }
  }

  Future<void> _init({
    bool attachToSession = false,
    bool autoPlay = true,
  }) async {
    try {
      if (attachToSession) {
        if (_handler?.currentItem == null && _deck?.isLoaded(_item) != true) {
          throw StateError('No tape is currently loaded.');
        }
      } else if (!await _loadSource()) {
        return;
      }
      try {
        await _player.setSpeed(_speed);
      } catch (_) {
        // Playback speed is optional; keep the saved value if unsupported.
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
      if (mounted) {
        setState(() {
          if (_handler != null) _syncNativeQueue(_player.sequenceState);
          _ready = true;
        });
      } else if (_handler == null) {
        return;
      }
      if (!attachToSession && autoPlay) {
        unawaited(_player.play().catchError(_showPlaybackError));
      }
    } catch (e) {
      _showPlaybackError(e);
    }
  }

  Future<bool> _loadSource() async {
    // The desktop path still loads one source at a time.
    if (_handler == null) {
      if (_player.playing) await _player.pause();
      await _player.setLoopMode(LoopMode.off);
    }
    if (Platform.isAndroid) {
      try {
        await FlutterForegroundTask.requestNotificationPermission();
      } catch (_) {}
    }
    if (!mounted) return false;
    final item = _item;
    final resumeAt = _consumeResume(item);
    if (_handler != null) {
      await _handler.loadQueue(
        _queue,
        initial: item,
        shuffle: _shuffle,
        repeat: _repeat,
        startAt: resumeAt,
      );
    } else if (_deck != null) {
      if (!_deck!.isLoaded(item)) {
        await _deck!.load(item);
        if (resumeAt != null) await _seekResume(resumeAt);
      } else if (!_startApplied && resumeAt != null) {
        await _seekResume(resumeAt);
      }
      _startApplied = true;
    } else {
      final file = File(item.localPath);
      final url = item.sourceUrl?.trim() ?? '';
      if (item.localPath.trim().isNotEmpty && file.existsSync()) {
        await _player.setFilePath(file.path);
      } else if (url.isNotEmpty) {
        await _player.setUrl(url);
      } else {
        throw StateError('No source');
      }
      if (resumeAt != null) await _seekResume(resumeAt);
    }
    return true;
  }

  Future<void> _playAt(
    int index, {
    bool automatic = false,
    bool replacingCurrent = false,
    bool autoPlay = true,
    bool saveCurrent = true,
  }) async {
    if ((!_ready && !_error) ||
        (_advancing && !automatic) ||
        index < 0 ||
        index >= _queue.length ||
        (index == _index && !replacingCurrent)) {
      return;
    }
    if (saveCurrent) await _saveCurrentProgress();
    if (_handler != null) {
      await _handler.skipToQueueItem(index).catchError(_showPlaybackError);
      return;
    }
    setState(() {
      _index = index;
      _ready = false;
      _error = false;
      _errorMessage = null;
    });
    await _init(autoPlay: autoPlay);
  }

  Future<void> _toggleShuffle() async {
    if (_handler != null) {
      await _handler
          .setShuffleMode(
            _shuffle
                ? AudioServiceShuffleMode.none
                : AudioServiceShuffleMode.all,
          )
          .catchError(_showPlaybackError);
      return;
    }
    setState(() {
      _shuffle = !_shuffle;
      _shuffledOrder = null;
    });
    _syncSkipHandlers();
    _preferences.saveMusic(shuffle: _shuffle);
  }

  Future<void> _shuffleAll() async {
    if (_handler != null) {
      await _handler.shuffleAll().catchError(_showPlaybackError);
      return;
    }
    setState(() {
      _shuffle = true;
      _shuffledOrder = null;
    });
    _preferences.saveMusic(shuffle: true);
    _syncSkipHandlers();
    await _next();
  }

  Future<void> _cycleRepeat() async {
    if (_handler != null) {
      await _handler.cycleRepeatMode().catchError(_showPlaybackError);
      return;
    }
    final next = _repeat.nextMusicMode;
    setState(() => _repeat = next);
    _preferences.saveMusic(repeat: next.name);
  }

  Future<void> _togglePlay() async {
    try {
      if (_player.playing) {
        await _player.pause();
        await _saveCurrentProgress();
      } else {
        if (_player.processingState == ProcessingState.completed) {
          await _player.seek(Duration.zero);
        }
        if (mounted) await _player.play();
      }
    } catch (error) {
      _showPlaybackError(error);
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
    if (_handler != null) {
      await _handler.skipToNext().catchError(_showPlaybackError);
      return;
    }
    await _skipDesktop(1);
  }

  Future<void> _previous() async {
    if (_queue.length < 2) return;
    if (_handler != null) {
      await _handler.skipToPrevious().catchError(_showPlaybackError);
      return;
    }
    await _skipDesktop(-1);
  }

  Future<void> _skipDesktop(int offset) async {
    final order = _desktopOrder;
    final index = order.indexOf(_item.id);
    if (index < 0) return;
    // Reaching the end of a shuffled pass and skipping forward means the user
    // wants more music, not the same rotation from the top.
    if (_shuffle && offset == 1 && index == order.length - 1) {
      await _startFreshPass();
      return;
    }
    final target = PlaybackOrder.adjacent(
      order: order,
      current: _item.id,
      offset: offset,
      wrap: true,
    );
    if (target != null) {
      await _playAt(_queue.indexWhere((item) => item.id == target));
    }
  }

  /// Draws a new shuffled pass that does not start with the finished tape.
  Future<void> _startFreshPass({bool saveCurrent = true}) async {
    if (_queue.length < 2) return;
    final ids = _queue.map((item) => item.id).toList(growable: false);
    final pass = PlaybackOrder.newPass(ids, after: _item.id);
    if (!mounted) return;
    setState(() => _shuffledOrder = pass);
    _syncSkipHandlers();
    final first = _queue.indexWhere((item) => item.id == pass.first);
    if (first >= 0) {
      await _playAt(first, automatic: true, saveCurrent: saveCurrent);
    }
  }

  bool _removeDesktopTrack(String id) {
    if (!_ready || _advancing || _queue.length < 2) return false;
    final index = _queue.indexWhere((item) => item.id == id);
    if (index < 0) return false;

    final current = _item.id;
    final removingCurrent = id == current;
    final successor = removingCurrent
        ? PlaybackOrder.adjacent(
            order: _desktopOrder,
            current: current,
            offset: 1,
            wrap: true,
          )
        : current;
    final wasPlaying = _player.playing;
    if (removingCurrent) unawaited(_saveCurrentProgress());
    setState(() {
      _queue.removeAt(index);
      if (!removingCurrent) {
        _index = _queue.indexWhere((item) => item.id == current);
      }
    });
    if (removingCurrent) {
      final next = _queue.indexWhere((item) => item.id == successor);
      unawaited(
        _playAt(
          next < 0 ? index.clamp(0, _queue.length - 1) : next,
          replacingCurrent: true,
          autoPlay: wasPlaying,
          saveCurrent: false,
        ),
      );
    }
    _syncSkipHandlers();
    return true;
  }

  Future<void> _setSpeed(double speed) async {
    if (!PlayerPreferences.speeds.contains(speed)) return;
    setState(() => _speed = speed);
    _preferences.saveMusic(speed: speed);
    try {
      await _player.setSpeed(speed);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not change playback speed.')),
        );
      }
    }
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    unawaited(_saveCurrentProgress());
    if (_ownsPlayer) {
      // Only this route owns its player; background/deck playback keeps its
      // timer armed after the screen closes.
      ref.read(sleepTimerProvider.notifier).cancel();
    }
    _stateSub?.cancel();
    _queueSub?.cancel();
    _errorSub?.cancel();
    _deck?.setSkipHandlers(enabled: false);
    if (MiniPlayerWindow.isActive) {
      unawaited(MiniPlayerWindow.exit());
    }
    if (_ownsPlayer) {
      _player.dispose();
    }
    super.dispose();
  }

  Future<void> _toggleMiniPlayer() async {
    if (!Platform.isWindows || _miniPlayerBusy) return;
    _miniPlayerBusy = true;
    try {
      if (MiniPlayerWindow.isActive) {
        await MiniPlayerWindow.exit();
      } else {
        await MiniPlayerWindow.enter();
      }
    } finally {
      _miniPlayerBusy = false;
    }
    if (mounted) {
      setState(() => _miniPlayer = MiniPlayerWindow.isActive);
    }
  }

  void _showLyrics() {
    final item = _item;
    var lyrics = TrackLyrics.read(item).then(
      (text) async =>
          (text: text, captions: await SubtitleSidecars.read(item.localPath)),
    );
    var searched = false;
    var showCaptions = false;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => FutureBuilder(
          future: lyrics,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const SafeArea(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    heightFactor: 1,
                    child: CircularProgressIndicator(),
                  ),
                ),
              );
            }
            final content = snapshot.data;
            if (content != null &&
                (content.text != null || content.captions.isNotEmpty)) {
              final hasBoth =
                  content.text != null && content.captions.isNotEmpty;
              final usingCaptions = content.text == null || showCaptions;
              return _lyricsView(
                content.text ?? '',
                item.id,
                usingCaptions ? content.captions : const [],
                changeSource: hasBoth
                    ? TextButton(
                        onPressed: () =>
                            refresh(() => showCaptions = !showCaptions),
                        child: Text(
                          usingCaptions
                              ? 'Show song lyrics'
                              : 'Show source subtitles',
                        ),
                      )
                    : null,
              );
            }
            final canSearch = TrackLyrics.lookupUri(item) != null;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(switch ((snapshot.hasError, searched, canSearch)) {
                      (true, _, _) => 'Could not reach LRCLIB. Try again.',
                      (_, true, _) =>
                        'LRCLIB has no matching lyrics for this track.',
                      (_, _, false) => 'No lyrics or source subtitles saved. Add a matching .lrc or .srt file beside the audio.',
                      _ =>
                        'No lyrics or source subtitles saved for this track.',
                    }),
                    if (canSearch)
                      TextButton(
                        onPressed: () => refresh(() {
                          searched = true;
                          lyrics = _findLyrics(item).then(
                            (text) =>
                                (text: text, captions: const <SubtitleCue>[]),
                          );
                        }),
                        child: const Text('Find on LRCLIB'),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<String?> _findLyrics(MediaItem item) async {
    final text = await TrackLyrics.find(item);
    if (text != null) {
      try {
        await TrackLyrics.save(item, text);
      } on FileSystemException {
        // Lyrics can still be displayed for a read-only media folder.
      }
    }
    return text;
  }

  Widget _lyricsView(
    String text,
    String itemId,
    List<SubtitleCue> captions, {
    Widget? changeSource,
  }) {
    final lines = captions.isNotEmpty
        ? [
            for (final cue in captions)
              (text: cue.text, start: cue.start, end: cue.end),
          ]
        : [
            for (final line in LrcParser.parse(text))
              (text: line.text, start: line.time, end: null),
          ];
    final header = [
      if (captions.isNotEmpty) const ListTile(title: Text('Source subtitles')),
      ?changeSource,
    ];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (context, controller) {
        if (lines.isEmpty) {
          return ListView(
            controller: controller,
            padding: const EdgeInsets.all(24),
            children: [...header, SelectableText(text)],
          );
        }
        final c = context.cassette;
        return StreamBuilder<Duration>(
          stream: _timeline,
          initialData: _player.position,
          builder: (context, snapshot) {
            final current = _item.id == itemId
                ? lines.lastIndexWhere(
                    (line) =>
                        line.start <= snapshot.requireData &&
                        (line.end == null || line.end! >= snapshot.requireData),
                  )
                : -1;
            return ListView.builder(
              controller: controller,
              itemCount: lines.length + header.length,
              itemBuilder: (context, i) {
                if (i < header.length) return header[i];
                final index = i - header.length;
                return ListTile(
                  title: Text(
                    lines[index].text,
                    style: index == current
                        ? TextStyle(
                            fontWeight: FontWeight.bold,
                            color: c.accent,
                          )
                        : null,
                  ),
                );
              },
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
    ref.read(sleepTimerProvider.notifier).start(minutes, () async {
      await _player.pause();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sleep timer: paused. Goodnight!')),
        );
      }
    });
  }

  void _cancelSleepTimer() {
    ref.read(sleepTimerProvider.notifier).cancel();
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
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => StreamBuilder<SequenceState>(
          stream: _handler == null ? null : _player.sequenceStateStream,
          builder: (context, snapshot) {
            final sequence = snapshot.data;
            final nativeQueue = sequence == null
                ? _queue
                : _handler!.itemsIn(sequence);
            final current = sequence?.currentIndex ?? _index;
            final List<({MediaItem item, int index})> entries;
            var canReorder = true;
            if (_handler != null) {
              final order = _player.shuffleModeEnabled
                  ? _player.effectiveIndices
                  : null;
              final validOrder =
                  order != null &&
                  order.length == nativeQueue.length &&
                  order.toSet().length == nativeQueue.length &&
                  order.every((i) => i >= 0 && i < nativeQueue.length);
              if (validOrder) {
                entries = [
                  for (final i in order) (item: nativeQueue[i], index: i),
                ];
                canReorder = false;
              } else {
                entries = [
                  for (var i = 0; i < nativeQueue.length; i++)
                    (item: nativeQueue[i], index: i),
                ];
              }
            } else {
              final order = _shuffle ? _desktopOrder : null;
              if (order != null && order.length == _queue.length) {
                entries = [
                  for (final id in order)
                    if (_queue.indexWhere((entry) => entry.id == id)
                        case final i when i >= 0)
                      (item: _queue[i], index: i),
                ];
                canReorder = false;
              } else {
                entries = [
                  for (var i = 0; i < _queue.length; i++)
                    (item: _queue[i], index: i),
                ];
              }
            }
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
                            'Up next (${entries.length})',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (entries.length > 1)
                            TextButton.icon(
                              icon: const Icon(Icons.shuffle_rounded, size: 18),
                              label: const Text('Shuffle all'),
                              onPressed: () {
                                unawaited(_shuffleAll());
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
                        buildDefaultDragHandles: canReorder,
                        padding: EdgeInsets.zero,
                        proxyDecorator: (child, index, animation) {
                          return Material(
                            elevation: 8,
                            color: c.surface,
                            child: child,
                          );
                        },
                        onReorderItem: entries.length > 1
                            ? (oldIndex, newIndex) {
                                if (!canReorder) return;
                                if (_handler != null) {
                                  unawaited(
                                    _handler
                                        .moveTrack(oldIndex, newIndex)
                                        .catchError(_showPlaybackError),
                                  );
                                  return;
                                }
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
                                refresh(() {});
                              }
                            : null,
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final item = entry.item;
                          final isCurrent = entry.index == current;
                          return _QueueTile(
                            key: ValueKey(item.id),
                            item: item,
                            isCurrent: isCurrent,
                            onTap: () {
                              unawaited(_playAt(entry.index));
                              Navigator.of(context).pop();
                            },
                            onRemove: entries.length > 1
                                ? () {
                                    if (_handler != null) {
                                      unawaited(
                                        _handler
                                            .removeTrack(item.id)
                                            .catchError(_showPlaybackError),
                                      );
                                      return;
                                    }
                                    if (_removeDesktopTrack(item.id)) {
                                      refresh(() {});
                                    }
                                  }
                                : null,
                          );
                        },
                      ),
                    ),
                    // Clear queue button
                    if (entries.length > 1)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: FilledButton.tonalIcon(
                          icon: const Icon(Icons.clear_all_rounded),
                          label: const Text('Clear queue'),
                          onPressed: () {
                            if (_handler != null) {
                              unawaited(
                                _handler.clearUpcoming().catchError(
                                  _showPlaybackError,
                                ),
                              );
                            } else {
                              if (_advancing || !_ready) return;
                              final currentItem = _item;
                              setState(() {
                                _queue = [currentItem];
                                _index = 0;
                                _shuffledOrder = null;
                              });
                              _syncSkipHandlers();
                            }
                            Navigator.of(context).pop();
                          },
                        ),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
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

  void _showTrackDetails() {
    final item = _item;
    final tags = item.audioTags;
    final fields = <(String, String?)>[
      ('Title', item.title),
      ('Contributing artist', tags?.artist ?? item.channel),
      ('Album', tags?.album),
      ('Album artist', tags?.albumArtist),
      ('Year', tags?.year?.toString()),
      ('Genre', tags?.genre),
      ('Track', tags?.track),
      ('Disc', tags?.disc),
      ('Composer', tags?.composer),
      ('Format', item.format.toUpperCase()),
    ];
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Track details'),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (label, value) in fields)
              if (value != null && value.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$label: ',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        TextSpan(text: value),
                      ],
                    ),
                  ),
                ),
          ],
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

  Widget _playbackControls(BuildContext context) {
    final c = context.cassette;
    final sleepActive = ref.watch(sleepTimerProvider).isActive;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Previous tape',
              iconSize: 40,
              icon: const Icon(Icons.skip_previous_rounded),
              onPressed: _queue.length > 1 ? _previous : null,
            ),
            const SizedBox(width: 8),
            StreamBuilder<PlayerState>(
              stream: _player.playerStateStream,
              builder: (context, snapshot) {
                final playing = snapshot.data?.playing ?? _player.playing;
                return IconButton(
                  tooltip: playing ? 'Pause' : 'Play',
                  alignment: Alignment.center,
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
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Next tape',
              iconSize: 40,
              icon: const Icon(Icons.skip_next_rounded),
              onPressed: _queue.length > 1 ? _next : null,
            ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Sleep timer',
              icon: Icon(
                Icons.bedtime_outlined,
                color: sleepActive ? c.accent : c.inkMuted,
              ),
              onPressed: _showSleepTimer,
            ),
            IconButton(
              tooltip: _shuffle ? 'Disable shuffle' : 'Enable shuffle',
              icon: Icon(
                Icons.shuffle_rounded,
                color: _shuffle ? c.accent : c.inkMuted,
              ),
              onPressed: _queue.length > 1 ? _toggleShuffle : null,
            ),
            IconButton(
              tooltip: 'Repeat: ${_repeat.musicLabel}',
              icon: Icon(switch (_repeat) {
                LoopMode.off => Icons.repeat_rounded,
                LoopMode.all => Icons.repeat_on_rounded,
                LoopMode.one => Icons.repeat_one_rounded,
              }, color: _repeat == LoopMode.off ? c.inkMuted : c.accent),
              onPressed: _cycleRepeat,
            ),
            PopupMenuButton<double>(
              tooltip: 'Playback speed',
              initialValue: _speed,
              onSelected: _setSpeed,
              itemBuilder: (_) => [
                for (final speed in PlayerPreferences.speeds)
                  PopupMenuItem<double>(value: speed, child: Text('${speed}x')),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.speed_rounded,
                      color: _speed == 1 ? c.inkMuted : c.accent,
                    ),
                    const SizedBox(width: 4),
                    Text('${_speed}x'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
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
            if (_ready && _item.isMp3)
              IconButton(
                tooltip: 'Track details',
                icon: const Icon(Icons.info_outline_rounded),
                onPressed: _showTrackDetails,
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
            : LayoutBuilder(
                builder: (context, viewport) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: viewport.maxHeight),
                    child: Padding(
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
                          if (_item.artistLabel case final artist?)
                            Text(
                              artist,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          if (_item.audioTags?.album case final album?)
                            Text(
                              [
                                album,
                                if (_item.audioTags?.year case final year?)
                                  '$year',
                              ].join(' · '),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          const SizedBox(height: 24),
                          StreamBuilder<Duration>(
                            stream: _timeline,
                            initialData: _player.position,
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
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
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
                          _playbackControls(context),
                        ],
                      ),
                    ),
                  ),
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
        subtitle: item.artistLabel != null
            ? Text(
                item.artistLabel!,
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
