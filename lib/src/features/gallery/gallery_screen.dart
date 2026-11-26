import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/design.dart';
import '../../services/app_mode.dart';
import '../../services/generation_service.dart';
import '../../services/media_service.dart';
import '../home/home_screen.dart';

enum GallerySort {
  newest('Newest first'),
  oldest('Oldest first'),
  byRoom('By room');

  const GallerySort(this.label);
  final String label;
}

final gallerySortProvider =
    StateProvider<GallerySort>((ref) => GallerySort.newest);

class GalleryScreen extends ConsumerWidget {
  const GalleryScreen({super.key});

  /// Masonry rhythm: varied tile heights so the gallery reads as a
  /// moodboard, not a spreadsheet. Deterministic per position.
  static const _heights = [232.0, 186.0, 198.0, 248.0, 206.0, 228.0];

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// Natural time, the way you'd say it: "Just now", "15 min ago",
  /// "3 hr ago", "Yesterday", "4 days ago", then "Jul 18".
  String _naturalTime(DateTime when) {
    final now = DateTime.now();
    final diff = now.difference(when);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(when.year, when.month, when.day);
    final dayDiff = today.difference(day).inDays;
    if (dayDiff == 0) return '${diff.inHours} hr ago';
    if (dayDiff == 1) return 'Yesterday';
    if (dayDiff < 7) return '$dayDiff days ago';
    return '${_months[when.month - 1]} ${when.day}'
        '${when.year == now.year ? '' : ', ${when.year}'}';
  }

  /// Pill text, avoiding whatever the section header already says:
  /// under a "Today" header show "15 min ago"; under "Yesterday" or a
  /// date header show the clock time; under room headers go natural.
  String _tileLabel(Design design, GallerySort sort) {
    final when = design.createdAt.toLocal();
    if (sort == GallerySort.byRoom) return _naturalTime(when);
    final now = DateTime.now();
    final isToday = when.year == now.year &&
        when.month == now.month &&
        when.day == now.day;
    if (isToday) return _naturalTime(when);
    final hour = when.hour % 12 == 0 ? 12 : when.hour % 12;
    final minute = when.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${when.hour < 12 ? 'AM' : 'PM'}';
  }

  String _dayLabel(DateTime when) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(when.year, when.month, when.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    final month = _months[when.month - 1];
    return when.year == now.year
        ? '$month ${when.day}'
        : '$month ${when.day}, ${when.year}';
  }

  /// Groups designs under section headers according to the sort mode.
  Map<String, List<Design>> _grouped(List<Design> list, GallerySort sort) {
    final sorted = [...list];
    switch (sort) {
      case GallerySort.newest:
        sorted.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case GallerySort.oldest:
        sorted.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      case GallerySort.byRoom:
        sorted.sort((a, b) {
          final room = a.roomType.index.compareTo(b.roomType.index);
          return room != 0
              ? room
              : b.createdAt.compareTo(a.createdAt);
        });
    }
    final groups = <String, List<Design>>{};
    for (final design in sorted) {
      final key = sort == GallerySort.byRoom
          ? design.roomType.label
          : _dayLabel(design.createdAt.toLocal());
      groups.putIfAbsent(key, () => []).add(design);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final designs = ref.watch(galleryDesignsProvider);
    final sort = ref.watch(gallerySortProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My designs'),
        actions: [
          PopupMenuButton<GallerySort>(
            icon: const Icon(Icons.swap_vert),
            tooltip: 'Sort',
            initialValue: sort,
            onSelected: (value) =>
                ref.read(gallerySortProvider.notifier).state = value,
            itemBuilder: (context) => [
              for (final option in GallerySort.values)
                PopupMenuItem(
                  value: option,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: option == sort
                            ? Icon(Icons.check,
                                size: 18, color: scheme.primary)
                            : null,
                      ),
                      Text(option.label),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
      body: designs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load designs: $e')),
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.grid_view_rounded,
                      size: 40,
                      color:
                          scheme.onSurfaceVariant.withValues(alpha: 0.5)),
                  const SizedBox(height: 12),
                  Text(
                    'Your designs will live here.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            );
          }
          final groups = _grouped(list, sort);
          return CustomScrollView(
            slivers: [
              for (final entry in groups.entries) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          entry.key,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontSize: 18),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${entry.value.length}',
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverMasonryGrid.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childCount: entry.value.length,
                    itemBuilder: (context, i) {
                      final design = entry.value[i];
                      return GestureDetector(
                        onTap: () =>
                            context.push('/design', extra: design),
                        onLongPress: () =>
                            _quickActions(context, ref, design),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: SizedBox(
                            height: _heights[i % _heights.length],
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                DesignThumb(pathOrUrl: design.afterUrl),
                                Positioned(
                                  left: 8,
                                  bottom: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.black45,
                                      borderRadius:
                                          BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      _tileLabel(design, sort),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          );
        },
      ),
    );
  }

  Future<void> _quickActions(
    BuildContext context,
    WidgetRef ref,
    Design design,
  ) async {
    HapticFeedback.lightImpact();
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.open_in_full),
              title: const Text('Open'),
              onTap: () => Navigator.pop(context, 'open'),
            ),
            ListTile(
              leading: const Icon(Icons.download_outlined),
              title: const Text('Save to Photos'),
              onTap: () => Navigator.pop(context, 'save'),
            ),
            ListTile(
              leading: const Icon(Icons.ios_share),
              title: const Text('Share'),
              onTap: () => Navigator.pop(context, 'share'),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Delete',
                style:
                    TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;

    switch (action) {
      case 'open':
        context.push('/design', extra: design);
      case 'save':
        final messenger = ScaffoldMessenger.of(context);
        try {
          await ref.read(mediaServiceProvider).saveToPhotos(design.afterUrl);
          messenger.showSnackBar(
            const SnackBar(content: Text('Saved to Photos')),
          );
        } catch (e) {
          messenger.showSnackBar(
            SnackBar(content: Text('Could not save: $e')),
          );
        }
      case 'share':
        final path =
            await ref.read(mediaServiceProvider).localCopy(design.afterUrl);
        await SharePlus.instance.share(
          ShareParams(files: [XFile(path)], text: shareText(design)),
        );
      case 'delete':
        await confirmAndDeleteDesign(context, ref, design);
    }
  }
}

/// Shared confirm-and-delete flow (gallery long-press + detail screen).
/// Returns true if the design was deleted.
Future<bool> confirmAndDeleteDesign(
  BuildContext context,
  WidgetRef ref,
  Design design,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete this design?'),
      content: const Text(
        'Removes it from your gallery and our servers. '
        'Copies saved to Photos stay on your phone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;

  final messenger = ScaffoldMessenger.of(context);
  try {
    await deleteDesignEverywhere(
      mode: ref.read(appModeProvider),
      designId: design.id,
    );
    ref.read(designHistoryProvider.notifier).remove(design.id);
    messenger.showSnackBar(const SnackBar(content: Text('Design deleted.')));
    return true;
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not delete: $e')),
    );
    return false;
  }
}
