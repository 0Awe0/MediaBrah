import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/media_item.dart';
import '../../core/models/playlist.dart';
import '../../core/playlists/playlist_transfer.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../../widgets/empty_state_card.dart';
import '../../widgets/media_thumbnail.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/section_header.dart';
import '../library/library_provider.dart';
import 'playlist_detail_screen.dart';
import 'playlist_provider.dart';
import 'choose_playlist_cover.dart';

class PlaylistsScreen extends ConsumerStatefulWidget {
  const PlaylistsScreen({super.key});

  @override
  ConsumerState<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends ConsumerState<PlaylistsScreen> {
  final TextEditingController _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _createPlaylist(BuildContext dialogContext) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    try {
      await ref.read(playlistProvider.notifier).create(name);
      _nameController.clear();
      if (dialogContext.mounted) {
        Navigator.of(dialogContext).pop();
      }
    } catch (e) {
      if (dialogContext.mounted) {
        ScaffoldMessenger.of(
          dialogContext,
        ).showSnackBar(SnackBar(content: Text('Failed to create mixtape: $e')));
      }
    }
  }

  void _showCreateDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('New mixtape'),
        content: TextField(
          controller: _nameController,
          decoration: const InputDecoration(hintText: 'Mixtape name'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => _createPlaylist(dialogContext),
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final state = ref.watch(playlistProvider);
    final library = ref.watch(libraryProvider);
    final notifier = ref.read(playlistProvider.notifier);

    return PageLayout(
      children: [
        Row(
          children: [
            const Expanded(
              child: PageHeader(title: 'Playlists', subtitle: 'Mixtape shelf'),
            ),
            IconButton(
              tooltip: 'Import playlist',
              icon: Icon(Icons.file_download_outlined, color: c.inkMuted),
              onPressed: _importPlaylist,
            ),
            IconButton(
              tooltip: 'Create playlist',
              icon: Icon(Icons.add_rounded, color: c.accent),
              onPressed: _showCreateDialog,
            ),
          ],
        ),
        const SizedBox(height: CassetteSpace.lg),
        // Smart playlists
        const SectionHeader(label: 'Smart mixtapes'),
        const SizedBox(height: CassetteSpace.md),
        _SmartPlaylistTile(
          icon: Icons.fiber_new_rounded,
          title: 'Recently added',
          subtitle: 'Last 20 tapes',
          count: notifier.recentlyAdded(library.revealed).length,
          onTap: () => _openSmart(
            context,
            'Recently added',
            notifier.recentlyAdded(library.revealed),
          ),
        ),
        _SmartPlaylistTile(
          icon: Icons.trending_up_rounded,
          title: 'Most played',
          subtitle: 'Your most-spun tapes',
          count: notifier.mostPlayed(library.revealed).length,
          onTap: () => _openSmart(
            context,
            'Most played',
            notifier.mostPlayed(library.revealed),
          ),
        ),
        _SmartPlaylistTile(
          icon: Icons.favorite_rounded,
          title: 'Favorites',
          subtitle: 'Tapes you love',
          count: notifier.favorites(library.revealed).length,
          onTap: () => _openSmart(
            context,
            'Favorites',
            notifier.favorites(library.revealed),
          ),
        ),
        const SizedBox(height: CassetteSpace.lg),
        const SectionHeader(label: 'Your mixtapes'),
        const SizedBox(height: CassetteSpace.md),
        if (state.playlists.isEmpty)
          EmptyStateCard(
            icon: Icons.queue_music_rounded,
            iconColor: c.mustard,
            title: 'Mixtape shelf is empty',
            message: 'Group tapes into playlists and give each one a label.',
            actionLabel: 'Create playlist',
            onAction: _showCreateDialog,
          )
        else
          for (final playlist in state.playlists)
            Padding(
              padding: const EdgeInsets.only(bottom: CassetteSpace.sm),
              child: _PlaylistTile(
                playlist: playlist,
                items: notifier.resolveItems(playlist, library.revealed),
                onDelete: () => notifier.delete(playlist.id),
                onRename: () => _renameDialog(playlist),
                onCover: () => choosePlaylistCover(context, ref, playlist.id),
                onResetCover: () =>
                    choosePlaylistCover(context, ref, playlist.id, reset: true),
                onOpen: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PlaylistDetailScreen(playlist: playlist),
                  ),
                ),
              ),
            ),
      ],
    );
  }

  void _openSmart(BuildContext context, String title, List<MediaItem> items) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _SmartPlaylistScreen(title: title, items: items),
      ),
    );
  }

  Future<void> _renameDialog(Playlist playlist) async {
    final controller = TextEditingController(text: playlist.name);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename mixtape'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty) {
      await ref.read(playlistProvider.notifier).rename(playlist.id, result);
    }
  }

  Future<void> _importPlaylist() async {
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import a mixtape'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: controller,
            minLines: 8,
            maxLines: 12,
            autofocus: true,
            style: CassetteTypography.monoStyle(size: 11),
            decoration: const InputDecoration(
              hintText: 'Paste M3U or JSON playlist content…',
              alignLabelWithHint: true,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (text == null || text.trim().isEmpty) return;

    try {
      final imported = PlaylistTransfer.decode(text);
      final playlist = await ref
          .read(playlistProvider.notifier)
          .importPlaylist(imported, ref.read(libraryProvider).revealed);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Imported "${playlist.name}" · ${playlist.itemIds.length} matched tapes.',
          ),
        ),
      );
    } on FormatException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not import that playlist.')),
      );
    }
  }
}

class _SmartPlaylistTile extends StatelessWidget {
  const _SmartPlaylistTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.count,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    return Padding(
      padding: const EdgeInsets.only(bottom: CassetteSpace.sm),
      child: CassettePanel(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: c.mustard),
          title: Text(title),
          subtitle: Text('$subtitle · $count tapes'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _PlaylistTile extends StatelessWidget {
  const _PlaylistTile({
    required this.playlist,
    required this.items,
    required this.onDelete,
    required this.onRename,
    required this.onOpen,
    required this.onCover,
    required this.onResetCover,
  });

  final Playlist playlist;
  final List<MediaItem> items;
  final VoidCallback onDelete;
  final VoidCallback onRename;
  final VoidCallback onOpen;
  final VoidCallback onCover;
  final VoidCallback onResetCover;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    return CassettePanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: SizedBox(
          width: 48,
          height: 48,
          child: playlist.coverPath != null
              ? MediaThumbnail(
                  filePath: playlist.coverPath,
                  width: 48,
                  height: 48,
                )
              : items.isEmpty
              ? Container(
                  decoration: BoxDecoration(
                    color: c.surfaceAlt,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.outline, width: 2),
                  ),
                  child: Icon(Icons.queue_music_rounded, color: c.mustard),
                )
              : _PlaylistCover(items: items),
        ),
        title: Text(playlist.name),
        subtitle: Text(
          '${items.length} tapes',
          style: CassetteTypography.monoStyle(size: 10, color: c.inkMuted),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) {
            if (v == 'rename') onRename();
            if (v == 'delete') onDelete();
            if (v == 'cover') onCover();
            if (v == 'reset_cover') onResetCover();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'cover', child: Text('Choose cover')),
            if (playlist.coverPath != null)
              const PopupMenuItem(
                value: 'reset_cover',
                child: Text('Use automatic cover'),
              ),
            const PopupMenuItem(value: 'rename', child: Text('Rename')),
            const PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
        onTap: onOpen,
      ),
    );
  }
}

class _PlaylistCover extends StatelessWidget {
  const _PlaylistCover({required this.items});

  final List<MediaItem> items;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final shown = items.take(4).toList();
    if (shown.length == 1) {
      return MediaThumbnail(
        url: shown.first.thumbnailUrl,
        filePath: shown.first.thumbnailPath,
        width: 48,
        height: 48,
      );
    }

    Widget cell(int index) {
      if (index >= shown.length) {
        return Expanded(child: ColoredBox(color: c.surfaceAlt));
      }
      final item = shown[index];
      return Expanded(
        child: MediaThumbnail(
          url: item.thumbnailUrl,
          filePath: item.thumbnailPath,
          width: 24,
          height: 24,
          radius: 0,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Column(
        children: [
          Expanded(child: Row(children: [cell(0), cell(1)])),
          Expanded(child: Row(children: [cell(2), cell(3)])),
        ],
      ),
    );
  }
}

class _SmartPlaylistScreen extends StatelessWidget {
  const _SmartPlaylistScreen({required this.title, required this.items});
  final String title;
  final List<MediaItem> items;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: items.isEmpty
          ? const Center(child: Text('No tapes here yet.'))
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, i) => ListTile(
                title: Text(items[i].title),
                subtitle: Text(items[i].format.toUpperCase()),
              ),
            ),
    );
  }
}
