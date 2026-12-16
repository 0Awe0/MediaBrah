import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/models/media_item.dart';
import '../../core/models/playlist.dart';
import '../../core/playlists/playlist_transfer.dart';
import '../../core/storage/storage_paths.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../core/services/sound_service.dart';
import '../../widgets/media_thumbnail.dart';
import '../library/library_provider.dart';
import '../player/music_player_screen.dart';
import '../player/video_player_screen.dart';
import 'playlist_provider.dart';
import 'choose_playlist_cover.dart';

class PlaylistDetailScreen extends ConsumerWidget {
  const PlaylistDetailScreen({super.key, required this.playlist});

  final Playlist playlist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.cassette;
    final playlistState = ref.watch(playlistProvider);
    final library = ref.watch(libraryProvider);
    final notifier = ref.read(playlistProvider.notifier);

    // Keep showing the latest stored version (name, order) after edits.
    final current = playlistState.playlists.firstWhere(
      (entry) => entry.id == playlist.id,
      orElse: () => playlist,
    );
    final items = notifier.resolveItems(current, library.revealed);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            if (current.coverPath != null) ...[
              MediaThumbnail(
                filePath: current.coverPath,
                width: 36,
                height: 36,
              ),
              const SizedBox(width: CassetteSpace.sm),
            ],
            Expanded(
              child: Text(current.name, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Choose playlist cover',
            icon: const Icon(Icons.image_outlined),
            onPressed: () => choosePlaylistCover(context, ref, current.id),
          ),
          IconButton(
            tooltip: 'Add tapes',
            icon: const Icon(Icons.playlist_add_rounded),
            onPressed: () => _addItems(context, ref, current, library.revealed),
          ),
          PopupMenuButton<String>(
            tooltip: 'Mixtape options',
            onSelected: (value) => value == 'reset_cover'
                ? choosePlaylistCover(context, ref, current.id, reset: true)
                : _export(context, current, items, value),
            itemBuilder: (_) => [
              if (current.coverPath != null)
                const PopupMenuItem(
                  value: 'reset_cover',
                  child: Text('Use automatic cover'),
                ),
              const PopupMenuItem(value: 'm3u', child: Text('Export as M3U')),
              const PopupMenuItem(value: 'json', child: Text('Export as JSON')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addItems(context, ref, current, library.revealed),
        icon: const Icon(Icons.playlist_add_rounded),
        label: const Text('Add tapes'),
      ),
      body: items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(CassetteSpace.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.queue_music_rounded, size: 48, color: c.mustard),
                    const SizedBox(height: CassetteSpace.md),
                    const Text('This mixtape is still blank.'),
                    const SizedBox(height: CassetteSpace.xs),
                    Text(
                      'Add tapes from your library to fill the reel.',
                      textAlign: TextAlign.center,
                      style: CassetteTypography.monoStyle(
                        size: 11,
                        color: c.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.all(CassetteSpace.lg),
              itemCount: items.length,
              onReorderItem: (oldIndex, newIndex) => notifier.reorder(
                current.id,
                oldIndex,
                newIndex,
                visibleIds: items.map((item) => item.id).toList(),
              ),
              itemBuilder: (context, index) {
                final item = items[index];
                return Card(
                  key: ValueKey(item.id),
                  margin: const EdgeInsets.only(bottom: CassetteSpace.sm),
                  child: ListTile(
                    leading: SizedBox(
                      width: 44,
                      height: 44,
                      child: MediaThumbnail(
                        url: item.thumbnailUrl,
                        filePath: item.thumbnailPath,
                        icon: item.kind == MediaKind.video
                            ? Icons.movie_rounded
                            : Icons.audiotrack_rounded,
                      ),
                    ),
                    title: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${item.format.toUpperCase()} · '
                      '${item.kind == MediaKind.video ? 'Video' : 'Audio'}',
                      style: CassetteTypography.monoStyle(
                        size: 10,
                        color: c.inkMuted,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: 'Remove from mixtape',
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                      onPressed: () => notifier.removeItem(current.id, item.id),
                    ),
                    onTap: () => _open(context, ref, item, items),
                  ),
                );
              },
            ),
    );
  }

  void _open(
    BuildContext context,
    WidgetRef ref,
    MediaItem item,
    List<MediaItem> playlistItems,
  ) {
    SoundService.instance.click();
    ref.read(libraryProvider.notifier).markPlayed(item.id);
    final queue = playlistItems
        .where((entry) => entry.kind == MediaKind.audio)
        .toList(growable: false);
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => item.kind == MediaKind.video
            ? VideoPlayerScreen(item: item)
            : MusicPlayerScreen(
                item: item,
                queue: queue.isEmpty ? null : queue,
              ),
      ),
    );
  }

  Future<void> _addItems(
    BuildContext context,
    WidgetRef ref,
    Playlist playlist,
    List<MediaItem> library,
  ) async {
    if (library.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Import some tapes before adding them to a mixtape.'),
        ),
      );
      return;
    }
    final existing = playlist.itemIds.toSet();
    if (library.every((item) => existing.contains(item.id))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Every tape is already on this mixtape.')),
      );
      return;
    }

    final result = await showDialog<List<String>>(
      context: context,
      builder: (_) => _AddTapesDialog(playlistId: playlist.id),
    );

    if (!context.mounted || result == null || result.isEmpty) return;
    final libraryNow = ref.read(libraryProvider);
    final allowed = libraryNow.revealed.map((item) => item.id).toSet();
    final itemIds = result.where(allowed.contains).toList();
    if (itemIds.isEmpty ||
        !ref.read(playlistProvider).playlists.any((p) => p.id == playlist.id)) {
      return;
    }
    await ref.read(playlistProvider.notifier).addItems(playlist.id, itemIds);
  }

  Future<void> _export(
    BuildContext context,
    Playlist playlist,
    List<MediaItem> items,
    String format,
  ) async {
    final content = format == 'json'
        ? PlaylistTransfer.toJson(playlist, items)
        : PlaylistTransfer.toM3u(playlist, items);

    String? savedPath;
    try {
      final folder = Directory(
        p.join(StoragePaths.appDataDirSync().path, 'exports'),
      );
      if (!folder.existsSync()) folder.createSync(recursive: true);
      final safeName = playlist.name
          .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
          .trim();
      final file = File(
        p.join(
          folder.path,
          '${safeName.isEmpty ? 'mixtape' : safeName}.${format == 'json' ? 'json' : 'm3u'}',
        ),
      );
      await file.writeAsString(content);
      savedPath = file.path;
    } catch (_) {
      savedPath = null;
    }

    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Export ${format.toUpperCase()}'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (savedPath != null) ...[
                Text(
                  'Saved to $savedPath',
                  style: CassetteTypography.monoStyle(size: 10),
                ),
                const SizedBox(height: CassetteSpace.sm),
              ],
              Container(
                height: 220,
                width: double.infinity,
                padding: const EdgeInsets.all(CassetteSpace.sm),
                decoration: BoxDecoration(
                  color: Theme.of(dialogContext)
                      .colorScheme
                      .surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(CassetteRadii.sm),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    content,
                    style: CassetteTypography.monoStyle(size: 11),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: content));
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Playlist copied to clipboard.'),
                  ),
                );
              }
            },
            child: const Text('Copy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

class _AddTapesDialog extends ConsumerStatefulWidget {
  const _AddTapesDialog({required this.playlistId});

  final String playlistId;

  @override
  ConsumerState<_AddTapesDialog> createState() => _AddTapesDialogState();
}

class _AddTapesDialogState extends ConsumerState<_AddTapesDialog> {
  final _search = TextEditingController();
  final _selected = <String>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final playlist = ref
        .watch(playlistProvider)
        .playlists
        .where((entry) => entry.id == widget.playlistId)
        .firstOrNull;
    final existing = playlist?.itemIds.toSet() ?? const <String>{};
    final available = {
      if (playlist != null)
        for (final item in library.revealed)
          if (!existing.contains(item.id)) item.id: item,
    };
    final query = _search.text.trim().toLowerCase();
    final matches = available.values
        .where((item) => query.isEmpty || item.matchesSearch(query))
        .toList();
    final selected = _selected.where(available.containsKey).toList();

    return AlertDialog(
      title: const Text('Add tapes'),
      content: SizedBox(
        width: 460,
        height: 420,
        child: Column(
          children: [
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Search library',
                hintText: 'Title, artist, or album',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: CassetteSpace.sm),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Text(
                        available.isEmpty
                            ? 'No tapes available to add.'
                            : 'No tapes match your search.',
                      ),
                    )
                  : ListView.builder(
                      key: ValueKey(query),
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final item = matches[index];
                        return CheckboxListTile(
                          key: ValueKey(item.id),
                          value: _selected.contains(item.id),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            [
                              ?item.artistLabel,
                              ?item.audioTags?.album,
                              item.kind == MediaKind.video ? 'Video' : 'Audio',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onChanged: (checked) => setState(() {
                            if (checked == true) {
                              _selected.add(item.id);
                            } else {
                              _selected.remove(item.id);
                            }
                          }),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: selected.isEmpty
              ? null
              : () => Navigator.of(context).pop(selected),
          child: Text('Add ${selected.length}'),
        ),
      ],
    );
  }
}
