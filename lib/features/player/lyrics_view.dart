import 'dart:async';
import 'dart:io';

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:material_ui/material_ui.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../core/lyrics/lrc_parser.dart';
import '../../core/lyrics/track_lyrics.dart';
import '../../core/models/media_item.dart';
import '../../core/subtitles/subtitle_sidecars.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/util/formatters.dart';

typedef _Line = ({Duration start, Duration? end, String text});

/// Keyed by track so a late lookup never replaces the next song's lyrics.
class LyricsView extends StatefulWidget {
  const LyricsView({
    super.key,
    required this.item,
    required this.timeline,
    required this.position,
    required this.onSeek,
  });

  final MediaItem item;
  final Stream<Duration> timeline;
  final Duration Function() position;
  final ValueChanged<Duration> onSeek;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  late Future<void> _loading = _load();
  String _text = '';
  List<_Line> _lyrics = [];
  List<_Line> _captions = [];
  bool _showCaptions = false;
  bool _searched = false;

  Future<void> _load({bool search = false}) async {
    final item = widget.item;
    final text = await (search
        ? TrackLyrics.find(item)
        : TrackLyrics.read(item));
    if (search && text != null) {
      try {
        await TrackLyrics.save(item, text);
      } on FileSystemException {
        // A read-only library can still display the result.
      }
    }
    _text = text?.trim() ?? '';
    _lyrics = [
      for (final line in LrcParser.parse(_text))
        (start: line.time, end: null, text: line.text),
    ];
    _captions = [
      for (final cue in await SubtitleSidecars.read(item.localPath))
        (start: cue.start, end: cue.end, text: cue.text),
    ];
    _showCaptions = _text.isEmpty && _captions.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: FutureBuilder<void>(
          future: _loading,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final lines = _showCaptions ? _captions : _lyrics;
            return Column(
              children: [
                ListTile(
                  leading: Icon(Icons.lyrics_rounded, color: c.accent),
                  title: Text(
                    widget.item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    _showCaptions
                        ? 'Source subtitles'
                        : widget.item.artistLabel ?? 'Song lyrics',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: _text.isNotEmpty && _captions.isNotEmpty
                      ? IconButton(
                          tooltip: _showCaptions
                              ? 'Show song lyrics'
                              : 'Show source subtitles',
                          icon: Icon(
                            _showCaptions
                                ? Icons.music_note
                                : Icons.subtitles_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _showCaptions = !_showCaptions),
                        )
                      : null,
                ),
                const Divider(height: 1),
                Expanded(
                  child: lines.isNotEmpty
                      ? _SyncedLines(
                          key: ValueKey(_showCaptions),
                          lines: lines,
                          timeline: widget.timeline,
                          position: widget.position(),
                          onSeek: widget.onSeek,
                        )
                      : _text.isNotEmpty
                      ? SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: SelectableText(
                            _text,
                            style: TextStyle(
                              color: c.ink,
                              fontSize: 21,
                              height: 1.65,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        )
                      : _empty(context, snapshot.hasError),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _empty(BuildContext context, bool failed) {
    final canSearch = TrackLyrics.lookupUri(widget.item) != null;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(
              Icons.music_note_rounded,
              color: context.cassette.accent,
              size: 40,
            ),
            const SizedBox(height: 12),
            Text(
              failed
                  ? 'Could not load lyrics. Try again.'
                  : _searched
                  ? 'No matching lyrics on LRCLIB.'
                  : 'No lyrics saved for this track.',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Add a matching .lrc or .srt file beside the audio.',
              textAlign: TextAlign.center,
            ),
            if (canSearch) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.search),
                label: const Text('Find on LRCLIB'),
                onPressed: () => setState(() {
                  _searched = true;
                  _loading = _load(search: true);
                }),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SyncedLines extends StatefulWidget {
  const _SyncedLines({
    super.key,
    required this.lines,
    required this.timeline,
    required this.position,
    required this.onSeek,
  });
  final List<_Line> lines;
  final Stream<Duration> timeline;
  final Duration position;
  final ValueChanged<Duration> onSeek;

  @override
  State<_SyncedLines> createState() => _SyncedLinesState();
}

class _SyncedLinesState extends State<_SyncedLines> {
  final _scroll = ItemScrollController();
  late final StreamSubscription<Duration> _subscription;
  late int _active;
  bool _follow = true;

  @override
  void initState() {
    super.initState();
    _active = _indexAt(widget.position);
    _subscription = widget.timeline.listen((time) {
      final index = _indexAt(time);
      if (index == _active) return;
      setState(() => _active = index);
      if (_follow && index >= 0) _center(index);
    });
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  int _indexAt(Duration time) {
    final lines = widget.lines;
    var low = 0;
    var high = lines.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (lines[mid].start <= time) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    if (low == 0) return -1;
    final end = lines[low - 1].end;
    return end != null && time > end ? -1 : low - 1;
  }

  void _center(int index) {
    if (!_scroll.isAttached) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(index: index, alignment: .34);
      return;
    }
    _scroll.scrollTo(
      index: index,
      alignment: .34,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    return Column(
      children: [
        Expanded(
          child: NotificationListener<UserScrollNotification>(
            onNotification: (event) {
              if (_follow && event.direction != ScrollDirection.idle) {
                setState(() => _follow = false);
              }
              return false;
            },
            child: ScrollablePositionedList.builder(
              itemScrollController: _scroll,
              initialScrollIndex: _active < 0 ? 0 : _active,
              initialAlignment: .34,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              itemCount: widget.lines.length,
              itemBuilder: (context, i) {
                final line = widget.lines[i];
                final active = i == _active;
                return Semantics(
                  selected: active,
                  button: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      setState(() => _follow = true);
                      widget.onSeek(line.start);
                      _center(i);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: active
                            ? c.accent.withValues(alpha: .14)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        line.text,
                        style: TextStyle(
                          fontSize: 22,
                          height: 1.35,
                          fontWeight: active
                              ? FontWeight.bold
                              : FontWeight.w600,
                          color: active ? c.ink : c.inkMuted,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (_follow)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              _active < 0
                  ? 'Tap a line to seek'
                  : '${formatDuration(widget.lines[_active].start)}  ·  Tap a line to seek',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          TextButton.icon(
            icon: const Icon(Icons.my_location_rounded),
            label: const Text('Follow lyrics'),
            onPressed: () {
              setState(() => _follow = true);
              _center(_active < 0 ? 0 : _active);
            },
          ),
      ],
    );
  }
}
