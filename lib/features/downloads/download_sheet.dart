import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/links/media_link.dart';
import '../../core/engine/download_extras.dart';
import '../../core/engine/media_metadata.dart';
import '../../core/settings/ui_preferences.dart';
import '../../core/theme/cassette_colors.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../core/util/formatters.dart';
import '../../widgets/media_thumbnail.dart';
import 'download_presets.dart';
import 'download_queue.dart';
import 'download_service.dart';

/// Opens the "how do you want this tape?" sheet. Returns true when a download
/// was queued.
Future<bool?> showDownloadSheet(
  BuildContext context,
  InspectedLink inspected, {
  DownloadPreset? initialPreset,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    enableDrag: false,
    isDismissible: false,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) =>
        _DownloadSheet(inspected: inspected, initialPreset: initialPreset),
  );
}

class _DownloadSheet extends ConsumerStatefulWidget {
  const _DownloadSheet({required this.inspected, this.initialPreset});

  final InspectedLink inspected;
  final DownloadPreset? initialPreset;

  @override
  ConsumerState<_DownloadSheet> createState() => _DownloadSheetState();
}

enum _SubtitleMode { off, english, srtEnglish, all }

/// Container choices for video downloads. yt-dlp remuxes where it can and
/// re-encodes only when a container cannot carry the source codecs.
enum _VideoContainer { mp4, mkv, webm, mov }

extension on _VideoContainer {
  String get label => switch (this) {
    _VideoContainer.mp4 => 'MP4',
    _VideoContainer.mkv => 'MKV',
    _VideoContainer.webm => 'WEBM',
    _VideoContainer.mov => 'MOV',
  };

  String get extension => switch (this) {
    _VideoContainer.mp4 => 'mp4',
    _VideoContainer.mkv => 'mkv',
    _VideoContainer.webm => 'webm',
    _VideoContainer.mov => 'mov',
  };
}

class _DownloadSheetState extends ConsumerState<_DownloadSheet> {
  late DownloadKind _kind;
  late DownloadPreset _preset;
  late bool _playlist;
  late MediaMetadata _metadata;
  bool _loadingDetails = false;
  String? _detailsError;
  _SubtitleMode _subtitleMode = _SubtitleMode.off;
  bool _trimEnabled = false;
  late bool _fetchLyrics;
  _VideoContainer _container = _VideoContainer.mp4;
  int? _bitrate;
  final Set<int> _selectedEntries = <int>{};
  late List<MediaMetadata> _entries;
  bool _loadingPlaylist = false;
  String? _playlistError;
  final TextEditingController _trimStartController = TextEditingController();
  final TextEditingController _trimEndController = TextEditingController();

  bool get _isPlaylistOnly {
    final link = _inspected.link;
    return link.playlistId != null && link.videoId == null;
  }

  InspectedLink get _inspected => widget.inspected;
  Iterable<int> get _downloadableEntries sync* {
    for (final (index, entry) in _entries.indexed) {
      if (entry.downloadUnavailableReason == null) yield index;
    }
  }

  bool get _isAndroidDirectVideo =>
      Platform.isAndroid &&
      _kind == DownloadKind.video &&
      !_playlist &&
      _inspected.link.source == MediaSource.direct;

  @override
  void dispose() {
    _trimStartController.dispose();
    _trimEndController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _fetchLyrics = UiPreferences().read('downloadLyrics')['enabled'] == true;
    _metadata = _inspected.metadata;
    _playlist = _inspected.startsAsPlaylist;
    _entries = _metadata.entries;
    final sources = _playlist ? _entries : [_metadata];
    final audioFirst =
        _inspected.link.isAudioSource ||
        (widget.inspected.loadFullMetadata == null &&
            !sources.any(
              (entry) => entry.formats.any((format) => format.hasVideo),
            ));
    final initial = widget.initialPreset;
    if (initial != null &&
        (initial.isAudio || !audioFirst || _inspected.startsAsPlaylist)) {
      _kind = initial.kind;
      _preset = initial;
    } else {
      _kind = audioFirst ? DownloadKind.audio : DownloadKind.video;
      _preset = audioFirst ? DownloadPreset.audioMp3 : DownloadPreset.videoBest;
    }
    _bitrate = _preset.defaultBitrate;
    if (_entries.isNotEmpty) {
      _selectedEntries.addAll(_downloadableEntries);
    }
    if (_playlist && _entries.isEmpty) {
      _playlistError = 'No downloadable entries were returned.';
    }
    if (widget.inspected.loadFullMetadata != null) unawaited(_loadDetails());
  }

  Future<void> _loadDetails() async {
    final load = _inspected.loadFullMetadata;
    if (load == null || _loadingDetails) return;
    setState(() {
      _loadingDetails = true;
      _detailsError = null;
    });
    try {
      final details = await load();
      if (mounted) setState(() => _metadata = details);
    } catch (_) {
      if (mounted) {
        setState(() => _detailsError = 'Could not check available qualities.');
      }
    } finally {
      if (mounted) setState(() => _loadingDetails = false);
    }
  }

  Future<void> _loadPlaylist() async {
    if (_loadingPlaylist) return;
    setState(() {
      _loadingPlaylist = true;
      _playlistError = null;
    });
    try {
      final metadata = await ref
          .read(downloadServiceProvider)
          .inspectPlaylist(_inspected.link);
      if (!mounted) return;
      setState(() {
        _entries = metadata.entries;
        _selectedEntries
          ..clear()
          ..addAll(_downloadableEntries);
        if (_entries.isEmpty) {
          _playlistError = 'No downloadable entries were returned.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _playlistError = 'Could not load the playlist. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _loadingPlaylist = false);
    }
  }

  void _togglePlaylist(bool value) {
    setState(() {
      _playlist = value;
      // A clip range applies to one tape, not every entry in a set.
      if (value) _trimEnabled = false;
    });
    if (value && _entries.isEmpty) _loadPlaylist();
  }

  List<DownloadPreset> get _presets {
    if (_kind == DownloadKind.audio) return DownloadPreset.audioPresets;
    if (_isAndroidDirectVideo) return const [DownloadPreset.videoBest];
    if (!_playlist && (_loadingDetails || _detailsError != null)) {
      return DownloadPreset.videoPresets;
    }
    return DownloadPreset.videoPresetsFor(
      _playlist
          ? _selectedEntries.map((index) => _entries[index])
          : [_metadata],
    );
  }

  DownloadPreset? _availablePreset(List<DownloadPreset> presets) =>
      presets.where((preset) => preset.id == _preset.id).firstOrNull ??
      (_playlist || _isAndroidDirectVideo ? presets.first : null);

  String _videoQualityHint(List<DownloadPreset> presets) {
    if (Platform.isAndroid) {
      return 'Android saves MP4 and combines separate video and audio when needed. '
          'Resolution choices are upper limits.';
    }
    if (presets.length > 2) return 'Resolution choices are upper limits.';
    return _playlist
        ? 'No preset resolution was reported for all selected tapes.'
        : 'The source did not report a supported preset resolution.';
  }

  bool get _subtitleSidecarsOnly =>
      Platform.isAndroid || _kind == DownloadKind.audio;

  List<_SubtitleMode> get _subtitleModes => _subtitleSidecarsOnly
      ? const [_SubtitleMode.off, _SubtitleMode.srtEnglish, _SubtitleMode.all]
      : _SubtitleMode.values;

  void _selectKind(DownloadKind kind) {
    if (kind == _kind) return;
    setState(() {
      _kind = kind;
      _preset = kind == DownloadKind.video
          ? DownloadPreset.videoBest
          : DownloadPreset.audioMp3;
      _bitrate = _preset.defaultBitrate;
    });
  }

  void _selectPreset(DownloadPreset preset) {
    setState(() {
      _preset = preset;
      _bitrate = preset.defaultBitrate;
    });
  }

  List<String> _buildExtras() {
    final subtitleMode =
        _subtitleMode == _SubtitleMode.english && _subtitleSidecarsOnly
        ? _SubtitleMode.srtEnglish
        : _subtitleMode;
    final extras = <String>[];
    switch (subtitleMode) {
      case _SubtitleMode.off:
        break;
      case _SubtitleMode.english:
        extras.addAll(['--embed-subs', '--sub-langs', 'en,en-orig']);
      case _SubtitleMode.srtEnglish:
        // Keep the subtitle as a sidecar .srt next to the media for players
        // that do not read embedded tracks.
        extras.addAll([
          '--write-subs',
          '--sub-langs',
          'en,en-orig',
          '--convert-subs',
          'srt',
        ]);
      case _SubtitleMode.all:
        extras.addAll([
          _subtitleSidecarsOnly ? '--write-subs' : '--embed-subs',
          '--sub-langs',
          'all',
          if (_subtitleSidecarsOnly) ...['--convert-subs', 'srt'],
        ]);
    }
    if (subtitleMode == _SubtitleMode.srtEnglish &&
        !Platform.isAndroid &&
        _inspected.link.isYouTube) {
      extras.add('--write-auto-subs');
    }
    if (_trimEnabled && !_playlist) {
      final start = _trimStartController.text.trim();
      final end = _trimEndController.text.trim();
      if (start.isNotEmpty || end.isNotEmpty) {
        extras.addAll([
          '--download-sections',
          '*${start.isEmpty ? '' : start}-${end.isEmpty ? '' : end}',
          '--force-keyframes-at-cuts',
        ]);
      }
    }
    if (_kind == DownloadKind.video && !Platform.isAndroid) {
      extras.addAll([
        '--merge-output-format',
        _container.extension,
        '--remux-video',
        _container.extension,
      ]);
    } else if (_preset.supportsBitrate) {
      extras.addAll([
        '--audio-quality',
        '${_bitrate ?? _preset.defaultBitrate}K',
      ]);
    }
    return extras;
  }

  void _queue() {
    final preset = _availablePreset(_presets);
    if (preset == null) return;
    final extras = _buildExtras();
    if (_trimEnabled && !_playlist) {
      final start = _trimStartController.text.trim();
      final end = _trimEndController.text.trim();
      if (parseDownloadSections('*$start-$end').isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Enter valid timestamps with the end after the start.',
            ),
          ),
        );
        return;
      }
    }
    final link = _inspected.link;
    final entries = _entries;
    final queue = ref.read(downloadQueueProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);

    if (_playlist) {
      if (_loadingPlaylist || entries.isEmpty) return;
      final selected = _selectedEntries.toList()..sort();
      if (selected.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Pick at least one tape from the set.')),
        );
        return;
      }

      // Queue each chosen entry on its own so it gets independent progress,
      // retry handling and a reliable library import. This also keeps playlist
      // downloads working on Android, whose engine fetches one video per job.
      // Embedded videos can all share the same page URL. Select by original
      // yt-dlp index so each job saves only the chosen item, even on retry.
      final indexed = !link.isYouTube;
      final urls = <Uri>[];
      for (final index in selected) {
        final uri = indexed ? link.uri : _entryUri(link, entries[index]);
        if (uri == null) {
          urls.clear();
          break;
        }
        urls.add(uri);
      }

      if (urls.length == selected.length) {
        for (var i = 0; i < selected.length; i++) {
          final entry = entries[selected[i]];
          queue.enqueue(
            url: urls[i],
            title: entry.title,
            preset: preset,
            thumbnailUrl: entry.thumbnailUrl ?? _metadata.thumbnailUrl,
            channel: entry.channelLabel,
            duration: entry.duration,
            extraArguments: [
              ...extras,
              if (indexed) ...[
                '--playlist-items',
                '${entry.playlistIndex ?? selected[i] + 1}',
              ],
            ],
            fetchLyrics:
                _kind == DownloadKind.audio && _fetchLyrics && !_trimEnabled,
          );
        }
        Navigator.of(context).pop(true);
        return;
      }

      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'A selected tape has no usable link. Deselect it and try again.',
          ),
        ),
      );
      return;
    }

    queue.enqueue(
      url: link.uri,
      title: _metadata.title,
      preset: preset,
      thumbnailUrl: _metadata.thumbnailUrl,
      channel: _metadata.channelLabel,
      duration: _metadata.duration,
      playlist: _playlist,
      extraArguments: extras,
      fetchLyrics: _kind == DownloadKind.audio && _fetchLyrics && !_trimEnabled,
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final metadata = _metadata;
    final unavailableReason = _playlist
        ? null
        : metadata.downloadUnavailableReason;
    final presets = _presets;
    final selectedPreset = _availablePreset(presets);
    final qualityDescription = _isAndroidDirectVideo
        ? 'Downloads the source file at its original quality.'
        : selectedPreset?.subtitle ??
              '${_preset.label} is unavailable. Choose another quality.';
    final link = _inspected.link;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Material(
          color: c.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(CassetteRadii.xl),
            ),
            side: BorderSide(color: c.outline, width: CassetteStroke.regular),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  CassetteSpace.lg,
                  CassetteSpace.sm,
                  CassetteSpace.lg,
                  CassetteSpace.md,
                ),
                child: _MediaSummary(
                  title: metadata.title,
                  channel: metadata.channelLabel,
                  host: link.displayHost,
                  duration: metadata.duration,
                  thumbnailUrl: metadata.thumbnailUrl,
                  source: link.source,
                  isLive: metadata.isLive,
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    CassetteSpace.lg,
                    CassetteSpace.md,
                    CassetteSpace.lg,
                    CassetteSpace.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (unavailableReason != null)
                        Text(unavailableReason)
                      else ...[
                        Text(
                          'SAVE AS',
                          style: CassetteTypography.tapeLabel(
                            size: 9.5,
                            color: c.inkMuted,
                          ),
                        ),
                        const SizedBox(height: CassetteSpace.sm),
                        Row(
                          children: [
                            Expanded(
                              child: _KindButton(
                                label: 'Video',
                                icon: Icons.movie_outlined,
                                selected: _kind == DownloadKind.video,
                                onTap: () => _selectKind(DownloadKind.video),
                              ),
                            ),
                            const SizedBox(width: CassetteSpace.sm),
                            Expanded(
                              child: _KindButton(
                                label: 'Audio',
                                icon: Icons.headphones_rounded,
                                selected: _kind == DownloadKind.audio,
                                onTap: () => _selectKind(DownloadKind.audio),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: CassetteSpace.lg),
                        Text(
                          'QUALITY',
                          style: CassetteTypography.tapeLabel(
                            size: 9.5,
                            color: c.inkMuted,
                          ),
                        ),
                        const SizedBox(height: CassetteSpace.sm),
                        Wrap(
                          spacing: CassetteSpace.sm,
                          runSpacing: CassetteSpace.sm,
                          children: [
                            for (final preset in presets)
                              ChoiceChip(
                                label: Text(
                                  _isAndroidDirectVideo
                                      ? 'Original'
                                      : preset.label,
                                ),
                                selected: preset == selectedPreset,
                                onSelected: (_) => _selectPreset(preset),
                                tooltip: _isAndroidDirectVideo
                                    ? qualityDescription
                                    : preset.subtitle,
                              ),
                          ],
                        ),
                        const SizedBox(height: CassetteSpace.sm),
                        Text(
                          qualityDescription,
                          style: CassetteTypography.monoStyle(
                            size: 10.5,
                            color: c.inkMuted,
                          ),
                        ),
                        if (!_playlist && _loadingDetails)
                          const Text(
                            'Checking which resolutions the source offers…',
                          ),
                        if (!_playlist && _detailsError != null)
                          TextButton(
                            onPressed: _loadDetails,
                            child: Text('${_detailsError!} Retry'),
                          ),
                        if (_kind == DownloadKind.video &&
                            !_isAndroidDirectVideo)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              _videoQualityHint(presets),
                              style: CassetteTypography.monoStyle(
                                size: 9.5,
                                color: c.inkMuted,
                              ),
                            ),
                          ),
                        if (_kind == DownloadKind.video &&
                            !Platform.isAndroid) ...[
                          const SizedBox(height: CassetteSpace.md),
                          Text(
                            'CONTAINER',
                            style: CassetteTypography.tapeLabel(
                              size: 9.5,
                              color: c.inkMuted,
                            ),
                          ),
                          const SizedBox(height: CassetteSpace.xs),
                          Wrap(
                            spacing: CassetteSpace.sm,
                            runSpacing: CassetteSpace.sm,
                            children: [
                              for (final container in _VideoContainer.values)
                                ChoiceChip(
                                  label: Text(container.label),
                                  selected: _container == container,
                                  onSelected: (_) =>
                                      setState(() => _container = container),
                                ),
                            ],
                          ),
                        ],
                        if (_kind == DownloadKind.audio &&
                            _preset.supportsBitrate) ...[
                          const SizedBox(height: CassetteSpace.md),
                          Text(
                            'BITRATE',
                            style: CassetteTypography.tapeLabel(
                              size: 9.5,
                              color: c.inkMuted,
                            ),
                          ),
                          const SizedBox(height: CassetteSpace.xs),
                          Wrap(
                            spacing: CassetteSpace.sm,
                            runSpacing: CassetteSpace.sm,
                            children: [
                              for (final bitrate in const [128, 192, 256, 320])
                                ChoiceChip(
                                  label: Text('$bitrate kbps'),
                                  selected:
                                      (_bitrate ?? _preset.defaultBitrate) ==
                                      bitrate,
                                  onSelected: (_) =>
                                      setState(() => _bitrate = bitrate),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: CassetteSpace.lg),
                        Text(
                          'EXTRAS',
                          style: CassetteTypography.tapeLabel(
                            size: 9.5,
                            color: c.inkMuted,
                          ),
                        ),
                        const SizedBox(height: CassetteSpace.sm),
                        if (_kind == DownloadKind.audio)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _fetchLyrics && !_trimEnabled,
                            onChanged: _trimEnabled
                                ? null
                                : (value) {
                                    setState(() => _fetchLyrics = value);
                                    UiPreferences().write('downloadLyrics', {
                                      'enabled': value,
                                    });
                                  },
                            title: const Text('Find song lyrics'),
                            subtitle: Text(
                              _trimEnabled ? 'Available for full tracks only.' : 'Send song details to LRCLIB and save matching lyrics for offline use.',
                            ),
                          ),
                        Text(
                          'Subtitles',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: CassetteSpace.xs),
                        Wrap(
                          spacing: CassetteSpace.sm,
                          runSpacing: CassetteSpace.sm,
                          children: [
                            for (final mode in _subtitleModes)
                              ChoiceChip(
                                label: Text(_subtitleLabel(mode)),
                                selected: _subtitleMode == mode,
                                onSelected: (_) =>
                                    setState(() => _subtitleMode = mode),
                              ),
                          ],
                        ),
                        if (_subtitleSidecarsOnly)
                          Text(
                            _kind == DownloadKind.audio
                                ? 'Source captions appear under Lyrics in the music player.'
                                : 'Android saves subtitles as .srt beside the video.',
                            style: CassetteTypography.monoStyle(
                              size: 10,
                              color: c.inkMuted,
                            ),
                          ),
                        const SizedBox(height: CassetteSpace.sm),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: _trimEnabled,
                          onChanged: _playlist
                              ? null
                              : (value) => setState(() => _trimEnabled = value),
                          title: const Text('Trim this tape'),
                          subtitle: Text(
                            _playlist
                                ? 'Available for single tapes only'
                                : 'Cut a section by timestamps',
                          ),
                          secondary: Icon(
                            Icons.content_cut_rounded,
                            color: c.inkMuted,
                          ),
                        ),
                        if (_trimEnabled && !_playlist) ...[
                          const SizedBox(height: CassetteSpace.xs),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _trimStartController,
                                  decoration: const InputDecoration(
                                    labelText: 'Start',
                                    hintText: '0:30',
                                  ),
                                  keyboardType: TextInputType.text,
                                ),
                              ),
                              const SizedBox(width: CassetteSpace.sm),
                              Expanded(
                                child: TextField(
                                  controller: _trimEndController,
                                  decoration: const InputDecoration(
                                    labelText: 'End',
                                    hintText: '1:30',
                                  ),
                                  keyboardType: TextInputType.text,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (_trimEnabled && !_playlist && Platform.isAndroid)
                          Text(
                            'Android re-encodes the cut for accurate clip boundaries. '
                            'Trimming can take extra time.',
                            style: CassetteTypography.monoStyle(
                              size: 10,
                              color: c.inkMuted,
                            ),
                          ),
                      ],
                      if (link.playlistId != null && !_isPlaylistOnly) ...[
                        const SizedBox(height: CassetteSpace.md),
                        _PlaylistToggle(
                          value: _playlist,
                          onChanged: _togglePlaylist,
                          count: _entries.length,
                        ),
                      ],
                      if (_playlist && _loadingPlaylist)
                        const Padding(
                          padding: EdgeInsets.all(CassetteSpace.md),
                          child: LinearProgressIndicator(),
                        ),
                      if (_playlist && _playlistError != null) ...[
                        Text(_playlistError!),
                        TextButton(
                          onPressed: _loadingPlaylist ? null : _loadPlaylist,
                          child: const Text('Retry playlist'),
                        ),
                      ],
                      if (_playlist && _entries.isNotEmpty) ...[
                        const SizedBox(height: CassetteSpace.md),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'TAPES IN THIS SET (${_entries.length})',
                                style: CassetteTypography.tapeLabel(
                                  size: 9.5,
                                  color: c.inkMuted,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => setState(() {
                                _selectedEntries
                                  ..clear()
                                  ..addAll(_downloadableEntries);
                              }),
                              child: const Text('All'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _selectedEntries.clear()),
                              child: const Text('None'),
                            ),
                          ],
                        ),
                        const SizedBox(height: CassetteSpace.xs),
                        Container(
                          height: 220,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              CassetteRadii.sm,
                            ),
                            border: Border.all(
                              color: c.outline,
                              width: CassetteStroke.regular,
                            ),
                          ),
                          child: ListView.builder(
                            padding: EdgeInsets.zero,
                            itemCount: _entries.length,
                            itemBuilder: (context, index) {
                              final entry = _entries[index];
                              final unavailable =
                                  entry.downloadUnavailableReason != null;
                              return CheckboxListTile(
                                dense: true,
                                value: _selectedEntries.contains(index),
                                title: Text(
                                  entry.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  [
                                    if (unavailable) 'Unavailable on Android',
                                    if (entry.channel != null) entry.channel!,
                                    if (entry.duration != null)
                                      formatDuration(entry.duration),
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: CassetteTypography.monoStyle(
                                    size: 10,
                                    color: c.inkMuted,
                                  ),
                                ),
                                onChanged: unavailable
                                    ? null
                                    : (checked) => setState(() {
                                        if (checked == true) {
                                          _selectedEntries.add(index);
                                        } else {
                                          _selectedEntries.remove(index);
                                        }
                                      }),
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  CassetteSpace.lg,
                  CassetteSpace.sm,
                  CassetteSpace.lg,
                  CassetteSpace.lg,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed:
                            unavailableReason != null ||
                                selectedPreset == null ||
                                (_playlist &&
                                    (_loadingPlaylist ||
                                        _selectedEntries.isEmpty))
                            ? null
                            : _queue,
                        icon: const Icon(
                          Icons.fiber_manual_record_rounded,
                          size: 18,
                        ),
                        label: Text(_buttonLabel),
                      ),
                    ),
                    const SizedBox(width: CassetteSpace.sm),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _buttonLabel {
    if (_playlist) {
      final count = _selectedEntries.length;
      if (count == 0) return 'Pick a tape';
      return count == 1 ? 'Record 1 tape' : 'Record $count tapes';
    }
    return 'Start recording';
  }
}

class _MediaSummary extends StatelessWidget {
  const _MediaSummary({
    required this.title,
    required this.channel,
    required this.host,
    required this.duration,
    required this.thumbnailUrl,
    required this.source,
    required this.isLive,
  });

  final String title;
  final String channel;
  final String host;
  final Duration? duration;
  final String? thumbnailUrl;
  final MediaSource source;
  final bool isLive;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MediaThumbnail(
          url: thumbnailUrl,
          width: 108,
          height: 68,
          icon: Icons.movie_outlined,
        ),
        const SizedBox(width: CassetteSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: CassetteSpace.xxs),
              Text(
                channel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: CassetteSpace.sm),
              Wrap(
                spacing: CassetteSpace.xs,
                runSpacing: CassetteSpace.xs,
                children: [
                  _Badge(
                    text: _sourceLabel(source),
                    color: _sourceColor(source, c),
                  ),
                  _Badge(text: host, color: c.surfaceAlt),
                  if (duration != null)
                    _Badge(text: formatDuration(duration), color: c.surfaceAlt),
                  if (isLive) _Badge(text: 'LIVE', color: c.mustard),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: CassetteSpace.sm,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(CassetteRadii.pill),
        border: Border.all(color: c.outline, width: CassetteStroke.hairline),
      ),
      child: Text(
        text,
        style: CassetteTypography.monoStyle(
          size: 9.5,
          weight: FontWeight.w700,
          color: c.tapeWindow,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _KindButton extends StatelessWidget {
  const _KindButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Material(
      color: selected ? c.accent : c.surfaceAlt,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CassetteRadii.sm),
        side: BorderSide(color: c.outline, width: CassetteStroke.regular),
      ),
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: selected ? c.onAccent : c.inkMuted),
              const SizedBox(width: CassetteSpace.sm),
              Text(
                label,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: selected ? c.onAccent : c.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistToggle extends StatelessWidget {
  const _PlaylistToggle({
    required this.value,
    required this.onChanged,
    required this.count,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Material(
      color: c.surfaceAlt,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CassetteRadii.sm),
        side: BorderSide(color: c.outline, width: CassetteStroke.regular),
      ),
      child: SwitchListTile(
        value: value,
        onChanged: onChanged,
        dense: true,
        title: const Text('Whole playlist'),
        subtitle: Text(
          count > 1 ? '$count tapes in this set' : 'Every tape in this set',
        ),
        secondary: Icon(Icons.queue_music_rounded, color: c.inkMuted),
      ),
    );
  }
}

String _subtitleLabel(_SubtitleMode mode) {
  return switch (mode) {
    _SubtitleMode.off => 'None',
    _SubtitleMode.english => 'Embed EN',
    _SubtitleMode.srtEnglish => 'SRT EN',
    _SubtitleMode.all => Platform.isAndroid ? 'SRT All' : 'All',
  };
}

/// Resolves a playlist entry to a single-video URL. Flat-playlist metadata
/// sometimes falls back to the playlist URL, so YouTube ids are rebuilt and
/// anything that still points at the whole set is rejected.
Uri? _entryUri(MediaLink link, MediaMetadata entry) {
  final direct = entry.webpageUrl;
  if (direct != null && direct.hasAuthority) {
    final looksLikePlaylist =
        direct.queryParameters.containsKey('list') ||
        direct.path.contains('/playlist') ||
        direct.path.contains('/sets/');
    if (!looksLikePlaylist && direct != link.uri) return direct;
  }
  if (link.isYouTube && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(entry.id)) {
    return Uri.parse('https://www.youtube.com/watch?v=${entry.id}');
  }
  return null;
}

String _sourceLabel(MediaSource source) {
  return switch (source) {
    MediaSource.youtube => 'YOUTUBE',
    MediaSource.youtubeMusic => 'YT MUSIC',
    MediaSource.soundcloud => 'SOUNDCLOUD',
    MediaSource.vimeo => 'VIMEO',
    MediaSource.direct => 'DIRECT',
    MediaSource.web => 'WEB',
  };
}

Color _sourceColor(MediaSource source, CassetteColors c) {
  return switch (source) {
    MediaSource.youtube => c.blush,
    MediaSource.youtubeMusic => c.teal,
    MediaSource.soundcloud => c.mustard,
    MediaSource.vimeo => c.teal,
    MediaSource.direct => c.surfaceAlt,
    MediaSource.web => c.surfaceAlt,
  };
}
