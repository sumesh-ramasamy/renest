import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/design.dart';
import '../../services/generation_service.dart';
import '../../services/media_service.dart';
import '../../widgets/before_after_slider.dart';
import '../../widgets/design_notes_section.dart';
import '../home/home_screen.dart';
import 'gallery_screen.dart';

/// Full view of a past design: compare, save, share, or take the same
/// room back through the style flow ("redesign / reimagine from here").
class DesignDetailScreen extends ConsumerStatefulWidget {
  const DesignDetailScreen({super.key, required this.design});
  final Design design;

  @override
  ConsumerState<DesignDetailScreen> createState() =>
      _DesignDetailScreenState();
}

class _DesignDetailScreenState extends ConsumerState<DesignDetailScreen> {
  bool _busy = false;

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final media = ref.read(mediaServiceProvider);
      await media.saveToPhotos(widget.design.afterUrl);
      messenger.showSnackBar(
        const SnackBar(content: Text('Saved to Photos (album "Renest")')),
      );
      await media.maybeRequestReview();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() async {
    final path =
        await ref.read(mediaServiceProvider).localCopy(widget.design.afterUrl);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(path)], text: shareText(widget.design)),
    );
  }

  /// Re-enters the style flow with either the ORIGINAL photo (fresh
  /// take on the real room) or THIS DESIGN as the new base (iterate on
  /// what's already there). The images ARE the options.
  Future<void> _designAgain() async {
    final design = widget.design;
    final fromDesign = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        Widget option({
          required String imageUrl,
          required String title,
          required String subtitle,
          required bool value,
        }) =>
            Expanded(
              child: GestureDetector(
                onTap: () => Navigator.pop(context, value),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            DesignThumb(pathOrUrl: imageUrl),
                            // Subtle scrim so the card reads as a button.
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: 0.25),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      style:
                          const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            );

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Start from…',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    option(
                      imageUrl: design.beforeUrl,
                      title: 'My original photo',
                      subtitle: 'A fresh take on your real room',
                      value: false,
                    ),
                    const SizedBox(width: 14),
                    option(
                      imageUrl: design.afterUrl,
                      title: 'This design',
                      subtitle: 'Keep going from here',
                      value: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (fromDesign == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final path = await ref.read(mediaServiceProvider).localCopy(
            fromDesign ? widget.design.afterUrl : widget.design.beforeUrl,
          );
      if (mounted) context.push('/style', extra: path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not load photo: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final design = widget.design;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('${design.style.label} · ${design.roomType.label}'),
        actions: [
          IconButton(
            tooltip: 'Delete design',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final deleted =
                  await confirmAndDeleteDesign(context, ref, design);
              if (deleted && context.mounted) Navigator.of(context).pop();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          GestureDetector(
            onTap: () => context.push('/viewer', extra: design),
            child: Stack(
              children: [
                BeforeAfterSlider(
                  beforePath: design.beforeUrl,
                  afterPath: design.afterUrl,
                  sizeToImage: true,
                ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.fullscreen,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Drag to compare with your original room',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            ),
          ),
          if (design.notes != null) ...[
            const SizedBox(height: 20),
            DesignNotesSection(notes: design.notes!),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : _save,
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Save'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _busy ? null : _share,
                  icon: const Icon(Icons.ios_share),
                  label: const Text('Share'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _designAgain,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Design this room again'),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Try a new style or fidelity on the same photo.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
