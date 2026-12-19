import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/media_item.dart';
import '../../core/player/deck_playback.dart';
import '../../core/security/app_lock.dart';
import '../../core/theme/cassette_colors.dart';
import '../../widgets/tape_progress_bar.dart';
import '../../core/services/sound_service.dart';
import '../downloads/download_flow.dart';
import '../player/video_player_screen.dart';
import '../playlists/playlist_provider.dart';
import '../playlists/playlists_screen.dart';
import '../player/embedded_deck_player.dart';
import '../player/music_player_screen.dart';
import '../player/play_random_button.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../core/util/formatters.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/cassette_deck.dart';
import '../../widgets/media_thumbnail.dart';
import '../../widgets/page_layout.dart';
import 'library_provider.dart';
import 'media_deletion.dart';
import 'vault_unlock_dialog.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  bool _importing = false;

  Future<void> _toggleVault() async {
    final notifier = ref.read(libraryProvider.notifier);
    final state = ref.read(libraryProvider);
    if (state.vaultUnlocked) {
      notifier.lockVault();
      return;
    }
    final unlocked = await showVaultUnlockDialog(context, ref);
    if (unlocked && mounted) notifier.unlockVault();
  }

  Future<void> _importFiles() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final files = await openFiles(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Video and audio',
            extensions: [
              'mp4',
              'mkv',
              'webm',
              'mov',
              'm4v',
              'mp3',
              'm4a',
              'aac',
              'opus',
              'ogg',
              'wav',
              'flac',
            ],
            mimeTypes: ['video/*', 'audio/*'],
          ),
        ],
      );
      if (!mounted || files.isEmpty) return;
      final added = await ref
          .read(libraryProvider.notifier)
          .importLocalFiles(files.map((file) => file.path));
      if (!mounted) return;
      final skipped = files.length - added;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported $added tapes.${skipped > 0 ? ' $skipped already present or could not be imported.' : ''}',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not import those files. Check the download folder and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  static const _tabs = <String>[
    'Videos',
    'Music',
    'Playlists',
    'Downloads',
    'History',
  ];

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(libraryProvider);
    final notifier = ref.read(libraryProvider.notifier);
    final c = context.cassette;

    return PageLayout.slivers(
      physics: const _LibraryScrollPhysics(),
      sliverBuilder: (width) => [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                title: 'Library',
                subtitle: 'Your shelf of tapes',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: state.vaultUnlocked
                          ? 'Lock private vault'
                          : 'Unlock private vault${state.vaultCount > 0 ? ' (${state.vaultCount})' : ''}',
                      onPressed: _toggleVault,
                      icon: Icon(
                        state.vaultUnlocked
                            ? Icons.lock_open_rounded
                            : Icons.lock_outline_rounded,
                        color: state.vaultUnlocked ? c.accent : c.inkMuted,
                      ),
                    ),
                    IconButton(
                      tooltip: _importing
                          ? 'Importing files…'
                          : 'Import media files',
                      onPressed: _importing ? null : _importFiles,
                      icon: _importing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.file_open_outlined),
                    ),
                    IconButton(
                      tooltip: 'Scan downloads folder',
                      icon: Icon(Icons.folder_open_rounded, color: c.inkMuted),
                      onPressed: () async {
                        final count = await notifier.scanAndImportDownloads();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              count > 0
                                  ? '$count ${count == 1 ? 'tape' : 'tapes'} added or updated.'
                                  : 'No library changes found.',
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: CassetteSpace.md),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < _tabs.length; i++) ...[
                      if (i > 0) const SizedBox(width: CassetteSpace.sm),
                      ChoiceChip(
                        label: Text(_tabs[i].toUpperCase()),
                        selected: state.selectedTab == i,
                        onSelected: (_) => notifier.setTab(i),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: CassetteSpace.md),
            ],
          ),
        ),
        _buildTabContent(state, notifier, c, width),
      ],
    );
  }

  Widget _buildTabContent(
    LibraryState state,
    LibraryNotifier notifier,
    CassetteColors c,
    double width,
  ) {
    switch (state.selectedTab) {
      case 0:
        return _MediaTab(
          items: state.visible.where((e) => e.kind == MediaKind.video).toList(),
          state: state,
          notifier: notifier,
          width: width,
          emptyIcon: Icons.video_library_rounded,
          emptyTitle: 'Your video shelf is empty',
          emptyMessage: 'Downloaded videos will line up here like tapes.',
          accent: c.teal,
        );
      case 1:
        return _MediaTab(
          items: state.visible.where((e) => e.kind == MediaKind.audio).toList(),
          state: state,
          notifier: notifier,
          width: width,
          emptyIcon: Icons.library_music_rounded,
          emptyTitle: 'Your music shelf is empty',
          emptyMessage: 'Saved audio tapes will appear here.',
          accent: c.accent,
        );
      case 2:
        return const PlaylistShelf();
      case 3:
        return _DownloadsTab(state: state, notifier: notifier);
      case 4:
        return _HistoryTab(state: state, notifier: notifier);
      default:
        return const SliverToBoxAdapter();
    }
  }
}

/// Flutter's image loader consults this only for uncached artwork. Delay
/// starting disk/network reads while new rows are still moving past the user.
class _LibraryScrollPhysics extends ScrollPhysics {
  const _LibraryScrollPhysics({super.parent});

  @override
  _LibraryScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _LibraryScrollPhysics(parent: buildParent(ancestor));

  @override
  bool recommendDeferredLoading(
    double velocity,
    ScrollMetrics metrics,
    BuildContext context,
  ) =>
      Scrollable.maybeOf(
            context,
            axis: Axis.vertical,
          )?.position.isScrollingNotifier.value ==
          true ||
      super.recommendDeferredLoading(velocity, metrics, context);
}

class _MediaTab extends StatelessWidget {
  const _MediaTab({
    required this.items,
    required this.state,
    required this.notifier,
    required this.width,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.accent,
  });

  final List<MediaItem> items;
  final LibraryState state;
  final LibraryNotifier notifier;
  final double width;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyMessage;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final formats = <String>{
      ...state.formats,
      if (state.format != null && state.format!.isNotEmpty) state.format!,
    }.toList()..sort();

    final filters = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Search
        TextField(
          onChanged: notifier.setQuery,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: 'Search tapes...',
          ),
        ),
        const SizedBox(height: CassetteSpace.sm),
        // Controls row
        _FilterRow(
          state: state,
          notifier: notifier,
          formats: formats,
          accent: accent,
        ),
        if (state.selectedTab == 1)
          SizedBox(
            width: double.infinity,
            child: PlayRandomButton(items: items),
          ),
        const SizedBox(height: CassetteSpace.md),
      ],
    );

    final wide = width >= 980 && items.isNotEmpty;
    final shelfWidth = wide
        ? width - CassetteSizes.sidebarWidth - CassetteSpace.lg
        : width;
    Widget shelf() {
      if (state.loading) {
        return const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('Loading tapes...')),
          ),
        );
      }
      if (items.isEmpty) {
        return SliverToBoxAdapter(
          child: EmptyStateCard(
            icon: emptyIcon,
            iconColor: accent,
            title: emptyTitle,
            message: emptyMessage,
          ),
        );
      }
      return state.viewMode == LibraryViewMode.grid
          ? _Grid(
              items: items,
              notifier: notifier,
              selectOnly: wide,
              width: shelfWidth,
            )
          : _List(items: items, notifier: notifier, selectOnly: wide);
    }

    final shelfSlivers = SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide) ...[
                _WideShelfHint(
                  message: 'Pick a tape — it drops onto the deck on the right.',
                ),
                const SizedBox(height: CassetteSpace.md),
              ],
              filters,
            ],
          ),
        ),
        shelf(),
      ],
    );
    if (!wide) return shelfSlivers;

    final selected =
        items.where((item) => item.id == state.selectedId).firstOrNull ??
        items.first;
    return SliverCrossAxisGroup(
      slivers: [
        shelfSlivers,
        SliverConstrainedCrossAxis(
          maxExtent: CassetteSizes.sidebarWidth + CassetteSpace.lg,
          sliver: SliverPadding(
            padding: const EdgeInsetsDirectional.only(start: CassetteSpace.lg),
            sliver: SliverToBoxAdapter(
              child: _WideDeck(selected: selected, notifier: notifier),
            ),
          ),
        ),
      ],
    );
  }
}

/// The desktop deck: a preview of the selected tape plus an embedded player
/// for Windows so audio can play without leaving the shelf.
class _WideDeck extends ConsumerWidget {
  const _WideDeck({required this.selected, required this.notifier});

  final MediaItem selected;
  final LibraryNotifier notifier;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deck = ref.watch(deckPlaybackProvider);
    return ListenableBuilder(
      listenable: deck,
      builder: (context, _) {
        final current = deck.current;
        final isCurrent = Platform.isWindows && current?.id == selected.id;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            BigCassettePlayer(
              item: selected,
              spinning: isCurrent && deck.playing,
              playing: isCurrent && deck.playing,
              onPlay: () {
                if (Platform.isWindows && selected.kind == MediaKind.audio) {
                  SoundService.instance.click();
                  notifier.markPlayed(selected.id);
                  notifier.select(selected.id);
                  if (isCurrent) {
                    unawaited(deck.toggle());
                  } else {
                    unawaited(deck.playItem(selected));
                  }
                } else {
                  openMedia(context, ref, selected, notifier);
                }
              },
              onToggleFavorite: () => notifier.toggleFavorite(selected.id),
            ),
            if (Platform.isWindows && current != null) ...[
              const SizedBox(height: CassetteSpace.sm),
              _NowPlayingPanel(
                deck: deck,
                item: current,
                onExpand: () => openMedia(
                  context,
                  ref,
                  current,
                  notifier,
                  startAt: deck.position,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _NowPlayingPanel extends ConsumerWidget {
  const _NowPlayingPanel({
    required this.deck,
    required this.item,
    required this.onExpand,
  });

  final DeckPlayback deck;
  final MediaItem item;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref
        .watch(libraryProvider)
        .items
        .where((entry) => entry.id == item.id)
        .firstOrNull;
    return EmbeddedDeckPlayer(
      controller: deck,
      favorite: live?.isFavorite,
      onExpand: onExpand,
      onToggleFavorite: live == null
          ? null
          : () => ref.read(libraryProvider.notifier).toggleFavorite(live.id),
    );
  }
}

/// A short line that explains the desktop shelf + deck interaction.
class _WideShelfHint extends StatelessWidget {
  const _WideShelfHint({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    return Semantics(
      liveRegion: true,
      child: Text(
        message,
        style: CassetteTypography.monoStyle(
          size: 10,
          color: c.inkMuted,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

/// The filter/sort/view controls shared by the narrow and wide shelf layouts.
class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.state,
    required this.notifier,
    required this.formats,
    required this.accent,
  });

  final LibraryState state;
  final LibraryNotifier notifier;
  final List<String> formats;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final channels = state.channels;
    final selectedChannel = channels.contains(state.channel)
        ? state.channel!
        : '';
    return Wrap(
      spacing: CassetteSpace.sm,
      runSpacing: CassetteSpace.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton<LibraryFilter>(
          value: state.filter,
          onChanged: (v) => v != null ? notifier.setFilter(v) : null,
          items: const [
            DropdownMenuItem(value: LibraryFilter.all, child: Text('All')),
            DropdownMenuItem(value: LibraryFilter.video, child: Text('Video')),
            DropdownMenuItem(value: LibraryFilter.audio, child: Text('Audio')),
          ],
        ),
        if (formats.length > 1 || state.format != null)
          DropdownButton<String>(
            value: state.format ?? '',
            onChanged: notifier.setFormat,
            items: [
              const DropdownMenuItem(value: '', child: Text('All formats')),
              for (final format in formats)
                DropdownMenuItem(
                  value: format,
                  child: Text(format.toUpperCase()),
                ),
            ],
          ),
        DropdownButton<LibrarySort>(
          value: state.sort,
          onChanged: (v) => v != null ? notifier.setSort(v) : null,
          items: const [
            DropdownMenuItem(value: LibrarySort.date, child: Text('Date')),
            DropdownMenuItem(value: LibrarySort.name, child: Text('Name')),
            DropdownMenuItem(value: LibrarySort.size, child: Text('Size')),
            DropdownMenuItem(
              value: LibrarySort.duration,
              child: Text('Duration'),
            ),
          ],
        ),
        if (channels.isNotEmpty)
          PopupMenuButton<String>(
            tooltip: 'Filter by artist or channel',
            initialValue: selectedChannel,
            onSelected: notifier.setChannel,
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: '',
                child: Text('All artists / channels'),
              ),
              for (final channel in channels)
                PopupMenuItem(
                  value: channel,
                  child: Text(
                    channel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220, minHeight: 48),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      selectedChannel.isEmpty
                          ? 'All artists / channels'
                          : selectedChannel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
        IconButton(
          tooltip: 'Grid view',
          icon: Icon(
            Icons.grid_view_rounded,
            color: state.viewMode == LibraryViewMode.grid ? accent : c.inkMuted,
          ),
          onPressed: () => notifier.setViewMode(LibraryViewMode.grid),
        ),
        IconButton(
          tooltip: 'List view',
          icon: Icon(
            Icons.view_list_rounded,
            color: state.viewMode == LibraryViewMode.list ? accent : c.inkMuted,
          ),
          onPressed: () => notifier.setViewMode(LibraryViewMode.list),
        ),
      ],
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({
    required this.items,
    required this.notifier,
    required this.selectOnly,
    required this.width,
  });
  final List<MediaItem> items;
  final LibraryNotifier notifier;
  final bool selectOnly;
  final double width;

  @override
  Widget build(BuildContext context) {
    final crossAxisCount = width < 450 ? 1 : (width < 700 ? 2 : 3);
    final columnWidth = (width - (crossAxisCount - 1) * 12) / crossAxisCount;
    final textScaler = MediaQuery.textScalerOf(context);
    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        mainAxisExtent: columnWidth * 9 / 16 + textScaler.scale(50) + 30,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) => _MediaCard(
        item: items[i],
        notifier: notifier,
        selectOnly: selectOnly,
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({
    required this.items,
    required this.notifier,
    required this.selectOnly,
  });
  final List<MediaItem> items;
  final LibraryNotifier notifier;
  final bool selectOnly;

  static const _spacing = 8.0;

  @override
  Widget build(BuildContext context) {
    Widget buildRow(BuildContext context, int index) {
      final item = items[index];
      return Padding(
        key: ValueKey(item.id),
        padding: const EdgeInsets.only(bottom: _spacing),
        child: _MediaListTile(
          item: item,
          notifier: notifier,
          selectOnly: selectOnly,
        ),
      );
    }

    // Fixed extents let Flutter jump straight to distant rows. Let large text
    // size the row naturally so accessibility settings never clip the labels.
    if (MediaQuery.textScalerOf(context) != TextScaler.noScaling) {
      return SliverList.builder(itemCount: items.length, itemBuilder: buildRow);
    }
    return SliverFixedExtentList.builder(
      itemExtent: _MediaListTile.minHeight + _spacing,
      itemCount: items.length,
      itemBuilder: buildRow,
    );
  }
}

/// Opens a library tape in the full player. Shared by the shelf cards, the
/// list tiles and the wide desktop deck so playback always goes through the
/// same route.
void openMedia(
  BuildContext context,
  WidgetRef ref,
  MediaItem item,
  LibraryNotifier notifier, {
  Duration? startAt,
}) {
  SoundService.instance.click();
  notifier.markPlayed(item.id);
  notifier.select(item.id);
  final queue = ref
      .read(libraryProvider)
      .revealed
      .where((entry) => entry.kind == MediaKind.audio)
      .toList(growable: false);
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      builder: (_) => item.kind == MediaKind.video
          ? VideoPlayerScreen(item: item)
          : MusicPlayerScreen(
              item: item,
              queue: queue.isEmpty ? null : queue,
              startAt: startAt,
            ),
    ),
  );
}

String _mediaCaption(MediaItem item) => [
  if (item.kind == MediaKind.audio) ?item.artistLabel,
  item.format.toUpperCase(),
  formatDuration(
    item.durationSeconds == null
        ? null
        : Duration(seconds: item.durationSeconds!),
  ),
].join(' · ');

class _MediaCard extends ConsumerWidget {
  const _MediaCard({
    required this.item,
    required this.notifier,
    this.selectOnly = false,
  });
  final MediaItem item;
  final LibraryNotifier notifier;
  final bool selectOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.cassette;
    final selected = ref.watch(
      libraryProvider.select((state) => state.selectedId == item.id),
    );
    return CassettePanel(
      padding: EdgeInsets.zero,
      borderColor: selected ? c.accent : null,
      borderWidth: selected ? CassetteStroke.thick : CassetteStroke.regular,
      child: InkWell(
        onTap: () {
          if (selectOnly) {
            SoundService.instance.click();
            notifier.select(item.id);
          } else {
            openMedia(context, ref, item, notifier);
          }
        },
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail area - fixed height to avoid layout issues in GridView
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: MediaThumbnail(
                    url: item.thumbnailUrl,
                    filePath: item.thumbnailPath,
                    icon: item.kind == MediaKind.video
                        ? Icons.movie_rounded
                        : Icons.audiotrack_rounded,
                  ),
                ),
                if (selected)
                  Positioned(
                    top: CassetteSpace.xs,
                    left: CassetteSpace.xs,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: CassetteSpace.sm,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: c.accent,
                        borderRadius: BorderRadius.circular(CassetteRadii.pill),
                        border: Border.all(
                          color: c.outline,
                          width: CassetteStroke.hairline,
                        ),
                      ),
                      child: Text(
                        'ON DECK',
                        style: CassetteTypography.monoStyle(
                          size: 8,
                          weight: FontWeight.w700,
                          color: c.onAccent,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: CassetteSpace.xs,
                  right: CassetteSpace.xs,
                  child: _MediaMenu(
                    item: item,
                    notifier: notifier,
                    compact: true,
                  ),
                ),
              ],
            ),
            // Info area
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _mediaCaption(item),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CassetteTypography.monoStyle(
                            size: 10,
                            color: c.inkMuted,
                          ),
                        ),
                      ),
                      if (item.isPrivate) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.lock_rounded, size: 12, color: c.accent),
                      ],
                    ],
                  ),
                  if (item.positionSeconds > 0 &&
                      (item.durationSeconds ?? 0) > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: TapeProgressBar(
                        value:
                            item.positionSeconds / (item.durationSeconds ?? 1),
                        height: 4,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaListTile extends ConsumerWidget {
  const _MediaListTile({
    required this.item,
    required this.notifier,
    this.selectOnly = false,
  });
  final MediaItem item;
  final LibraryNotifier notifier;
  final bool selectOnly;

  static const minHeight = 64.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.cassette;
    final selected = ref.watch(
      libraryProvider.select((state) => state.selectedId == item.id),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(CassetteRadii.lg),
      side: BorderSide(
        color: selected ? c.accent : c.outline,
        width: selected ? CassetteStroke.thick : CassetteStroke.regular,
      ),
    );
    return Material(
      color: c.surface,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: () {
          if (selectOnly) {
            SoundService.instance.click();
            notifier.select(item.id);
            return;
          }
          openMedia(context, ref, item, notifier);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                MediaThumbnail(
                  width: 48,
                  height: 48,
                  url: item.thumbnailUrl,
                  filePath: item.thumbnailPath,
                  showLoadingIndicator: false,
                  icon: item.kind == MediaKind.video
                      ? Icons.movie_rounded
                      : Icons.audiotrack_rounded,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                      Text(
                        _mediaCaption(item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CassetteTypography.monoStyle(
                          size: 10,
                          color: c.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: item.isFavorite
                      ? 'Remove from favorites'
                      : 'Add to favorites',
                  icon: Icon(
                    item.isFavorite
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: item.isFavorite ? c.accent : c.inkMuted,
                  ),
                  onPressed: () => notifier.toggleFavorite(item.id),
                ),
                _MediaMenu(item: item, notifier: notifier),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Overflow actions shared by the grid cards and the list tiles.
class _MediaMenu extends ConsumerWidget {
  const _MediaMenu({
    required this.item,
    required this.notifier,
    this.compact = false,
  });

  final MediaItem item;
  final LibraryNotifier notifier;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.cassette;
    final button = PopupMenuButton<String>(
      tooltip: 'Tape actions',
      icon: Icon(
        Icons.more_vert_rounded,
        size: compact ? 18 : 24,
        color: c.inkMuted,
      ),
      padding: compact ? EdgeInsets.zero : const EdgeInsets.all(8),
      onSelected: (value) => _onSelected(context, ref, value),
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'add_to_playlist',
          child: Text('Add to mixtape'),
        ),
        PopupMenuItem(
          value: 'vault',
          child: Text(
            item.isPrivate ? 'Remove from private vault' : 'Move to vault',
          ),
        ),
        if (item.sourceUrl != null && item.sourceUrl!.isNotEmpty)
          const PopupMenuItem(value: 'redownload', child: Text('Re-download')),
        const PopupMenuItem(
          value: 'forget',
          child: Text('Remove from library only'),
        ),
        if (item.localPath.isNotEmpty)
          PopupMenuItem(
            value: 'delete',
            child: Text(
              'Delete from device',
              style: TextStyle(color: c.danger),
            ),
          ),
      ],
    );

    if (!compact) return button;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.outline, width: CassetteStroke.hairline),
      ),
      child: button,
    );
  }

  Future<void> _onSelected(
    BuildContext context,
    WidgetRef ref,
    String value,
  ) async {
    switch (value) {
      case 'add_to_playlist':
        await _addToPlaylist(context, ref, item);
      case 'vault':
        await _togglePrivate(context, ref);
      case 'redownload':
        final url = item.sourceUrl;
        if (url != null && url.isNotEmpty) {
          await inspectAndDownload(context, ref, url);
        }
      case 'forget':
        final messenger = ScaffoldMessenger.of(context);
        await notifier.remove(item.id);
        if (messenger.mounted && item.localPath.isNotEmpty) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'File kept on device. Review it in Settings → Removed files.',
              ),
            ),
          );
        }
      case 'delete':
        await confirmMediaDeletion(context, ref, item.localPath, id: item.id);
    }
  }

  Future<void> _togglePrivate(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    if (item.isPrivate) {
      await notifier.setPrivate(item.id, false);
      messenger.showSnackBar(
        const SnackBar(content: Text('Tape taken out of the private vault.')),
      );
      return;
    }

    if (!AppLock.instance.isEnabledSync()) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('The vault needs a lock'),
          content: const Text(
            'Turn on App lock (PIN) in Settings first. The private vault uses '
            'that PIN to keep tapes off the shelf.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Got it'),
            ),
          ],
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Move to private vault?'),
        content: const Text(
          'This tape will disappear from the shelf until you unlock the vault.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Move to vault'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await notifier.setPrivate(item.id, true);
    messenger.showSnackBar(
      const SnackBar(content: Text('Tape hidden in the private vault.')),
    );
  }
}

Future<void> _addToPlaylist(
  BuildContext context,
  WidgetRef ref,
  MediaItem item,
) async {
  final playlists = ref.read(playlistProvider).playlists;
  final messenger = ScaffoldMessenger.of(context);
  if (playlists.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('No mixtapes yet — make one in the Playlists tab.'),
      ),
    );
    return;
  }

  final selected = await showDialog<String>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      title: const Text('Add to mixtape'),
      children: [
        for (final playlist in playlists)
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop(playlist.id),
            child: Text(playlist.name),
          ),
      ],
    ),
  );
  if (selected == null) return;
  await ref.read(playlistProvider.notifier).addItems(selected, [item.id]);
  messenger.showSnackBar(
    const SnackBar(content: Text('Added to your mixtape.')),
  );
}

class _DownloadsTab extends StatelessWidget {
  const _DownloadsTab({required this.state, required this.notifier});
  final LibraryState state;
  final LibraryNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final downloaded = state.revealed;
    if (downloaded.isEmpty) {
      return const SliverToBoxAdapter(
        child: EmptyStateCard(
          icon: Icons.download_rounded,
          title: 'No downloads yet',
          message: 'Downloaded tapes will appear here.',
        ),
      );
    }
    return _List(items: downloaded, notifier: notifier, selectOnly: false);
  }
}

class _HistoryTab extends StatelessWidget {
  const _HistoryTab({required this.state, required this.notifier});
  final LibraryState state;
  final LibraryNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final history = state.recentlyPlayed;
    if (history.isEmpty) {
      return const SliverToBoxAdapter(
        child: EmptyStateCard(
          icon: Icons.history_rounded,
          title: 'Nothing played yet',
          message: 'Tapes you play will show up here.',
        ),
      );
    }
    return _List(items: history, notifier: notifier, selectOnly: false);
  }
}
